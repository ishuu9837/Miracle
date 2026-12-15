import XCTest
@testable import Miracle

/// No user document or configured output folder may enter this suite.
private struct Scratch: Sendable {
    let root: URL
    let a: URL
    let b: URL
    let out: URL
    let journals: URL
    var fm: FileManager { .default }

    static func checked(_ path: URL, under root: URL) throws -> URL {
        let real = path.standardizedFileURL.resolvingSymlinksInPath()
        guard path.isFileURL, real.path.hasPrefix(root.path + "/") else { throw POSIXError(.EPERM) }
        return real
    }

    init() throws {
        let tmp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        guard tmp.path == "/tmp" || tmp.path.hasPrefix("/tmp/") || tmp.path.hasPrefix("/private/tmp/") || tmp.path == "/private/tmp" ||
              ((tmp.path.hasPrefix("/private/var/folders/") || tmp.path.hasPrefix("/var/folders/")) && tmp.pathComponents.contains("T")) else {
            throw POSIXError(.EPERM)
        }
        let id = ProcessInfo.processInfo.environment["MIRACLE_CRASH_TEST_ID"] ?? UUID().uuidString
        guard UUID(uuidString: id) != nil else { throw POSIXError(.EPERM) }
        root = try Self.checked(tmp.appendingPathComponent("batch-" + id), under: tmp)
        if ProcessInfo.processInfo.environment["MIRACLE_CRASH_TEST_ID"] == nil {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        a = try Self.checked(root.appendingPathComponent("a.txt"), under: root)
        b = try Self.checked(root.appendingPathComponent("b.txt"), under: root)
        out = try Self.checked(root.appendingPathComponent("a-converted.md"), under: root)
        journals = try Self.checked(root.appendingPathComponent("journal"), under: root)
        if !fm.fileExists(atPath: a.path) {
            try Data("first".utf8).write(to: a, options: .withoutOverwriting)
            try Data("other".utf8).write(to: b, options: .withoutOverwriting)
        }
    }

    func cleanup() throws {
        _ = try Self.checked(root, under: fm.temporaryDirectory.resolvingSymlinksInPath())
        try fm.removeItem(at: root)
    }

    func run(_ inputs: [URL]? = nil, destination: URL? = nil,
             progress: @escaping @Sendable (Double) -> Void = { _ in },
             hook: @escaping BatchCommit.Observer = { _ in }) async throws -> [URL] {
        let files = try (inputs ?? [a, b]).map { try Self.checked($0, under: root) }
        let folder = try destination.map { try Self.checked($0, under: fm.temporaryDirectory.resolvingSymlinksInPath()) }
        _ = try Self.checked(journals, under: root)
        let job = JobQueue(journalRoot: journals) { event in
            switch event {
            case .publishing(_, let url), .published(_, let url), .staged(_, let url):
                _ = try Self.checked(url, under: folder ?? root)
            }
            try hook(event)
        }
        let option = FileOption(id: "md", title: "Markdown", symbol: "doc", kind: .convert(.document, "md"))
        return try await job.run(option: option, inputs: files, parameters: .init(outputFolder: folder)) { progress($0) }
    }

    func checkClean() throws {
        let names = try fm.contentsOfDirectory(atPath: root.path)
        XCTAssertFalse(names.contains { $0.hasPrefix(".miracle-") || $0.hasSuffix(".md") })
        if fm.fileExists(atPath: journals.path) {
            XCTAssertEqual(try fm.contentsOfDirectory(atPath: journals.path), [])
        }
        XCTAssertEqual(try Data(contentsOf: a), Data("first".utf8))
    }
}

final class BatchCommitTests: XCTestCase {
    private func tamper(_ action: @escaping @Sendable (URL) throws -> Void, expected: String) async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        do {
            _ = try await s.run(hook: { event in
                if case .published(1, let url) = event { try action(url) }
                if case .publishing(2, _) = event { throw POSIXError(.EIO) }
            })
            XCTFail("Second publication must fail")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(s.out.lastPathComponent), "HUD must list preserved files")
        }
        XCTAssertEqual(try String(contentsOf: s.out, encoding: .utf8), expected)
    }

    func testReplacementSurvives() async throws {
        try await tamper({ url in
            try FileManager.default.moveItem(at: url, to: url.appendingPathExtension("original"))
            try Data("other".utf8).write(to: url, options: .withoutOverwriting)
        }, expected: "other")
    }

    func testIdenticalReplacementSurvives() async throws {
        try await tamper({ url in
            let original = url.appendingPathExtension("original")
            try FileManager.default.moveItem(at: url, to: original)
            try FileManager.default.copyItem(at: original, to: url)
        }, expected: "first")
    }

    func testSameSizeEditSurvives() async throws {
        try await tamper({ url in
            let file = try FileHandle(forWritingTo: url)
            try file.write(contentsOf: Data("edits".utf8))
            try file.close()
        }, expected: "edits")
    }

    func testCancellationDuringStaging() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        do {
            _ = try await s.run(progress: { progress in
                if progress == 0.5 {
                    XCTAssertFalse(s.fm.fileExists(atPath: s.out.path))
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            })
            XCTFail()
        } catch is CancellationError {}
        try s.checkClean()
    }

    func testCancellationDuringCommit() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        do {
            _ = try await s.run(hook: { event in
                if case .published(1, _) = event {
                    XCTAssertTrue(s.fm.fileExists(atPath: s.journals.path))
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            })
            XCTFail()
        } catch is CancellationError {}
        try s.checkClean()
    }

    func testFinalInputFailsWithoutEarlyPublication() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        try Data().write(to: s.b)
        do {
            _ = try await s.run(progress: { _ in XCTAssertFalse(s.fm.fileExists(atPath: s.out.path)) })
            XCTFail("Empty output must fail")
        } catch {}
        try s.checkClean()
    }

    func testCompetingCreatorWins() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        do {
            _ = try await s.run(hook: { event in
                if case .publishing(1, let url) = event {
                    try Data("winner".utf8).write(to: url, options: .withoutOverwriting)
                }
            })
            XCTFail()
        } catch {}
        XCTAssertEqual(try String(contentsOf: s.out, encoding: .utf8), "winner")
    }

    func testDiskFullDuringCommit() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        do {
            _ = try await s.run(hook: { event in
                if case .publishing(2, _) = event {
                    XCTAssertTrue(s.fm.fileExists(atPath: s.journals.path))
                    throw POSIXError(.ENOSPC)
                }
            })
            XCTFail()
        } catch let e as POSIXError { XCTAssertEqual(e.code, .ENOSPC) }
        try s.checkClean()
    }

    func testSuccessfulBatchNames() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        let results = try await s.run([s.a, s.a, s.b])
        XCTAssertEqual(results.map(\.lastPathComponent), ["a-converted.md", "a-converted 2.md", "b-converted.md"])
        XCTAssertEqual(try results.map { try String(contentsOf: $0, encoding: .utf8) }, ["first", "first", "other"])
    }

    func testCrossVolumePublication() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        let tmp = s.fm.temporaryDirectory.resolvingSymlinksInPath()
        let mount = try Scratch.checked(tmp.appendingPathComponent("miracle-test-volume"), under: tmp)
        guard s.fm.fileExists(atPath: mount.path),
              try s.fm.attributesOfFileSystem(forPath: mount.path)[.systemNumber] as? NSNumber !=
                s.fm.attributesOfFileSystem(forPath: s.root.path)[.systemNumber] as? NSNumber else {
            throw XCTSkip("Requires a second temporary filesystem mounted at TMPDIR/miracle-test-volume")
        }
        let dest = try Scratch.checked(mount.appendingPathComponent(UUID().uuidString), under: mount)
        try s.fm.createDirectory(at: dest, withIntermediateDirectories: false)
        defer { try? s.fm.removeItem(at: dest) }
        let results = try await s.run(destination: dest)
        XCTAssertEqual(try results.map { try String(contentsOf: $0, encoding: .utf8) }, ["first", "other"])
        XCTAssertTrue(results.allSatisfy { $0.deletingLastPathComponent().path == dest.path })
    }

    func testInterruptedCommitRecovery() async throws {
        let s = try Scratch()
        if ProcessInfo.processInfo.environment["MIRACLE_CRASH_TEST_ID"] != nil {
            _ = try await s.run(hook: { event in
                if case .published(1, _) = event { _exit(77) }
            })
            return XCTFail("Child never reached first publication")
        }
        defer { try? s.cleanup() }
        try crashAfterFirstPublish(s)
        XCTAssertEqual(try CommitJournal.recover(at: s.journals), [])
        XCTAssertEqual(try CommitJournal.recover(at: s.journals), [])
        try s.checkClean()
    }

    private func crashAfterFirstPublish(_ s: Scratch) throws {
        let child = Process()
        let runner = URL(fileURLWithPath: CommandLine.arguments[0])
        guard runner.lastPathComponent == "xctest" else { throw XCTSkip("Run with SwiftPM XCTest") }
        child.executableURL = runner
        child.arguments = ["-XCTest", "MiracleTests.BatchCommitTests/testInterruptedCommitRecovery",
                           Bundle(for: Self.self).bundlePath]
        var env = ProcessInfo.processInfo.environment
        env["MIRACLE_CRASH_TEST_ID"] = String(s.root.lastPathComponent.dropFirst(6))
        child.environment = env
        child.currentDirectoryURL = s.root
        child.standardOutput = FileHandle.nullDevice
        try child.run()
        child.waitUntilExit()
        XCTAssertEqual(child.terminationStatus, 77)
        XCTAssertTrue(s.fm.fileExists(atPath: s.out.path))
    }

    // This reproduction uses only the original JobQueue API. It can be run
    // against v0.3.0 unchanged, without the deterministic commit observer.
    func testOriginalReplacementReproduction() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        try Data([0xff]).write(to: s.b)
        let option = FileOption(id: "md", title: "Markdown", symbol: "doc", kind: .convert(.document, "md"))
        do {
            _ = try await JobQueue().run(option: option, inputs: [s.a, s.b], parameters: .init()) { value in
                guard value == 0.5 else { return }
                do {
                    if s.fm.fileExists(atPath: s.out.path) {
                        try s.fm.moveItem(at: s.out, to: s.out.appendingPathExtension("old"))
                    }
                    try Data("user".utf8).write(to: s.out, options: .withoutOverwriting)
                } catch { XCTFail("Could not install replacement: \(error)") }
            }
            XCTFail("Invalid UTF-8 must fail")
        } catch {}
        XCTAssertEqual(try String(contentsOf: s.out, encoding: .utf8), "user")
    }

    func testReplacementOnCancel() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        do {
            _ = try await s.run(hook: { event in
                if case .published(1, let url) = event {
                    try s.fm.moveItem(at: url, to: url.appendingPathExtension("moved"))
                    try Data("user".utf8).write(to: url, options: .withoutOverwriting)
                    withUnsafeCurrentTask { $0?.cancel() }
                }
            })
            XCTFail()
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(s.out.lastPathComponent))
        }
        XCTAssertEqual(try String(contentsOf: s.out, encoding: .utf8), "user")
    }

    func testSymlinkReplacement() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        do {
            _ = try await s.run(hook: { event in
                if case .published(1, let url) = event {
                    try s.fm.moveItem(at: url, to: url.appendingPathExtension("moved"))
                    try s.fm.createSymbolicLink(at: url, withDestinationURL: s.b)
                }
                if case .publishing(2, _) = event { throw POSIXError(.EIO) }
            })
            XCTFail()
        } catch {
            XCTAssertTrue(error.localizedDescription.contains(s.out.lastPathComponent))
        }
        XCTAssertEqual(try s.fm.destinationOfSymbolicLink(atPath: s.out.path), s.b.path)
        XCTAssertEqual(try Data(contentsOf: s.b), Data("other".utf8))
    }

    func testRejectOutsideRootBeforeIO() throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        XCTAssertThrowsError(try Scratch.checked(s.root.deletingLastPathComponent(), under: s.root))
        XCTAssertThrowsError(try Scratch.checked(s.root.appendingPathComponent("../other"), under: s.root))
    }

    func testModifiedPackageSurvives() throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        let package = try Scratch.checked(s.root.appendingPathComponent("original.pages"), under: s.root)
        try s.fm.createDirectory(at: package, withIntermediateDirectories: false)
        try Data("first".utf8).write(to: package.appendingPathComponent("body"))
        let batch = BatchCommit(root: s.journals) { event in
            if case .published(1, let url) = event {
                let target = try Scratch.checked(url.appendingPathComponent("body"), under: s.root)
                try Data("edited".utf8).write(to: target)
                throw POSIXError(.EIO)
            }
        }
        try batch.stage(package, in: s.root, stem: "new", ext: "pages")
        XCTAssertThrowsError(try batch.publish())
        XCTAssertEqual(try Data(contentsOf: s.root.appendingPathComponent("new.pages/body")), Data("edited".utf8))
    }

    func testRecoveryPreservesReplacedOutput() throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        try crashAfterFirstPublish(s)
        let original = s.out.appendingPathExtension("original")
        try s.fm.moveItem(at: s.out, to: original)
        try s.fm.copyItem(at: original, to: s.out)
        let warnings = try CommitJournal.recover(at: s.journals)
        XCTAssertEqual(warnings, [s.out.path])
        XCTAssertEqual(try Data(contentsOf: s.out), Data("first".utf8))
        XCTAssertEqual(try CommitJournal.recover(at: s.journals), [])
    }

    func testCannotJournalNeverPublishes() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        try Data("occupied".utf8).write(to: s.journals, options: .withoutOverwriting)
        do {
            _ = try await s.run(hook: { event in
                if case .publishing = event { XCTFail("No publication without a journal") }
            })
            XCTFail("A blocked journal directory must stop publication")
        } catch {}
        XCTAssertEqual(try Data(contentsOf: s.journals), Data("occupied".utf8))
        XCTAssertFalse(s.fm.fileExists(atPath: s.out.path))
        XCTAssertFalse(try s.fm.contentsOfDirectory(atPath: s.root.path).contains { $0.hasPrefix(".miracle-") })
    }

    func testOrphanCleanupSkipsLiveJobsAndUsesNoFinalName() throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        var batch: BatchCommit? = BatchCommit(root: s.journals) { _ in }
        try batch?.stage(s.a, in: s.root, stem: "a-converted", ext: "md")
        try Data("user".utf8).write(to: s.out, options: .withoutOverwriting)
        XCTAssertEqual(try CommitJournal.recover(at: s.journals), [])
        XCTAssertTrue(try s.fm.contentsOfDirectory(atPath: s.root.path).contains { $0.hasPrefix(".miracle-") })
        batch = nil // Simulate exit before intent creation.
        XCTAssertEqual(try CommitJournal.recover(at: s.journals), [])
        XCTAssertEqual(try Data(contentsOf: s.out), Data("user".utf8))
        XCTAssertFalse(try s.fm.contentsOfDirectory(atPath: s.root.path).contains { $0.hasPrefix(".miracle-") })
        XCTAssertEqual(try s.fm.contentsOfDirectory(atPath: s.journals.path), [])
    }

    func testOrphanCleanupPreservesModifiedPayloadAndUntrackedFolders() throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        var batch: BatchCommit? = BatchCommit(root: s.journals) { event in
            if case .staged(_, let url) = event {
                try Data("user".utf8).write(to: Scratch.checked(url, under: s.root))
            }
        }
        try batch?.stage(s.a, in: s.root, stem: "test", ext: "md")
        batch = nil
        let unrelated = s.root.appendingPathComponent(".miracle-" + UUID().uuidString)
        try s.fm.createDirectory(at: unrelated, withIntermediateDirectories: false)
        let warnings = try CommitJournal.recover(at: s.journals)
        let item = try Scratch.checked(URL(fileURLWithPath: XCTUnwrap(warnings.first)), under: s.root)
        XCTAssertEqual(try Data(contentsOf: item), Data("user".utf8))
        XCTAssertTrue(s.fm.fileExists(atPath: unrelated.path))
    }

    func testStaleJournalCleanupPreservesUnknownFiles() throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        try s.fm.createDirectory(at: s.journals, withIntermediateDirectories: false,
                                 attributes: [.posixPermissions: 0o700])
        let bad = UUID().uuidString + ".json"
        for (name, text) in [(UUID().uuidString + ".json.tmp", "unfinished"),
                             (UUID().uuidString + ".json", "[]"), (UUID().uuidString + ".pending", ""),
                             ("unrelated.json", "keep"), (bad, "corrupt")] {
            XCTAssertTrue(s.fm.createFile(atPath: s.journals.appendingPathComponent(name).path,
                                          contents: Data(text.utf8), attributes: [.posixPermissions: 0o600]))
        }
        XCTAssertEqual(try CommitJournal.recover(at: s.journals), [s.journals.appendingPathComponent(bad).path])
        XCTAssertEqual(Set(try s.fm.contentsOfDirectory(atPath: s.journals.path)), [bad, "unrelated.json"])
    }

    @MainActor func testLaunchRecoveryDoesNotWaitOnMainThread() async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        var batch: BatchCommit? = BatchCommit(root: s.journals) { _ in }
        try batch?.stage(s.a, in: s.root, stem: "test", ext: "md")
        batch = nil
        let gate = DispatchSemaphore(value: 0)
        let work = CommitJournal.launchRecovery(at: s.journals) {
            XCTAssertFalse(Thread.isMainThread)
            XCTAssertEqual(gate.wait(timeout: .now() + 3), .success)
        }
        gate.signal()
        let warnings = try await work.value
        XCTAssertEqual(warnings, [])
        try s.checkClean()
    }

    @MainActor func testLaunchQueuesConversionUntilJournalUnlocks() async throws {
        try await checkLaunchQueue(cancelFirst: false)
    }

    @MainActor func testCancelQueuedConversionDoesNotReleaseRecovery() async throws {
        try await checkLaunchQueue(cancelFirst: true)
    }

    @MainActor private func checkLaunchQueue(cancelFirst: Bool) async throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        let suite = "miracle-recovery-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let model = AppModel(historyLocation: try Scratch.checked(s.root.appendingPathComponent("history"), under: s.root),
                             settings: SettingsStore(defaults: defaults), queue: JobQueue(journalRoot: s.journals))
        model.settings.outputFolder = s.root
        defer { model.settings.outputFolder = nil }
        let option = FileOption(id: "md", title: "Markdown", symbol: "doc", kind: .convert(.document, "md"))
        model.selected = [s.a]
        model.beginLaunchRecovery()
        defer { model.endLaunchRecovery() }
        do {
            let held = try CommitJournal(root: s.journals)
            defer { withExtendedLifetime(held) {} }
            for cancel in (cancelFirst ? [true, false] : [false]) {
                model.run(option)
                // Give the task a chance to suspend while a real exclusive lock is held.
                let limit = ContinuousClock.now + .seconds(2)
                while model.running && model.detail == s.a.lastPathComponent && ContinuousClock.now < limit {
                    await Task.yield()
                }
                XCTAssertTrue(model.running)
                XCTAssertTrue(model.detail.hasPrefix("Waiting for interrupted conversions"))
                try s.checkClean()
                if cancel {
                    model.cancel()
                    let deadline = ContinuousClock.now + .seconds(2)
                    while model.running && ContinuousClock.now < deadline { await Task.yield() }
                    XCTAssertEqual(model.message, "Cancelled")
                    try s.checkClean()
                }
            }
        }
        model.endLaunchRecovery()
        await model.task?.value
        XCTAssertFalse(model.failed, model.detail)
        XCTAssertEqual(model.outputs.map(\.lastPathComponent), ["a-converted.md"])
        XCTAssertEqual(try Data(contentsOf: s.out), Data("first".utf8))
    }

    func testStagedFileHasIndependentIdentityAndBytes() throws {
        let s = try Scratch()
        defer { try? s.cleanup() }
        let batch = BatchCommit(root: s.journals) { event in
            guard case .staged(_, let staged) = event else { return }
            let target = try Scratch.checked(staged, under: s.root)
            let id = try s.fm.attributesOfItem(atPath: target.path)[.systemFileNumber] as? NSNumber
            let original = try s.fm.attributesOfItem(atPath: s.a.path)[.systemFileNumber] as? NSNumber
            XCTAssertNotEqual(try XCTUnwrap(id), try XCTUnwrap(original))
            let file = try FileHandle(forWritingTo: s.a)
            try file.write(contentsOf: Data("other".utf8))
            try file.close()
        }
        try batch.stage(s.a, in: s.root, stem: "result", ext: "md")
        let output = try XCTUnwrap(batch.publish().first)
        XCTAssertEqual(try Data(contentsOf: output), Data("first".utf8))
        XCTAssertEqual(try Data(contentsOf: s.a), Data("other".utf8))
    }
}
