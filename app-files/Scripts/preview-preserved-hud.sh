#!/bin/bash
# Manual QA only. Inject a disposable test into the private checkout, never the app.
source "$(dirname "$0")/test-workspace.sh"
case "${1:-preview}" in
preview) export MIRACLE_HUD_PREVIEW_SECONDS=30 ;;
--check) export MIRACLE_HUD_PREVIEW_SECONDS=1 ;;
*) echo "Usage: bash Scripts/preview-preserved-hud.sh [--check]" >&2; exit 64 ;;
esac
cat >> app-files/Tests/Unit/BatchCommitTests.swift <<'SWIFT'

import AppKit

extension BatchCommitTests {
    @MainActor func testManualPreservedHUD() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        let replacement = Data("temporary replacement".utf8)
        let original = try Scratch.checked(s.root.appendingPathComponent("old-output"), under: s.root)
        let notice: AppError
        do {
            _ = try await s.run(hook: { event in
                if case .published(1, let url) = event {
                    guard url == s.out else { throw POSIXError(.EPERM) }
                    try s.fm.moveItem(at: url, to: original)
                    try replacement.write(to: url, options: .withoutOverwriting)
                }
                if case .publishing(2, _) = event { throw POSIXError(.EIO) }
            })
            return XCTFail("Expected the second publication to fail")
        } catch let error as AppError {
            notice = error
        }
        XCTAssertEqual(try Data(contentsOf: s.out), replacement)
        XCTAssertTrue(notice.localizedDescription.contains(s.out.path))
        _ = NSApplication.shared
        let app = AppDelegate()
        app.model.dismissHUD = { [weak app] in app?.dismissHUD() }
        app.model.fail(notice)
        app.openHUD()
        app.completeHUD()
        defer { app.dismissHUD() }
        XCTAssertTrue(app.resultVisible)
        print(app.model.detail)
        let seconds = ProcessInfo.processInfo.environment["MIRACLE_HUD_PREVIEW_SECONDS"] == "30" ? 30 : 1
        let deadline = ContinuousClock.now + .seconds(seconds)
        while app.resultVisible && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(try Data(contentsOf: s.out), replacement)
    }
}
SWIFT
checked_suite 1 --filter 'BatchCommitTests[./]testManualPreservedHUD$'
