import SwiftUI
import AppKit

@main struct MiracleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene { Settings { EmptyView() } }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    private var statusItem: NSStatusItem?
    private var gesture: GestureEngine?
    private var windows: [String: NSWindow] = [:]
    private var hudDismissal: Task<Void, Never>?
    private var hudGeneration = 0
    var resultDismissDelay: Duration = .seconds(4)
    var resultVisible: Bool { windows["hud"]?.isVisible == true }
    var resultWindowLevel: NSWindow.Level? { windows["hud"]?.level }

    func applicationDidFinishLaunching(_ notification: Notification) {
        model.beginLaunchRecovery()
        NSApp.setActivationPolicy(.accessory)
        let wheel = WheelController(model: model); model.wheelController = wheel
        gesture = GestureEngine(model: model); gesture?.start()
        model.showHUD = { [weak self] in self?.openHUD() }
        model.finishHUD = { [weak self] in self?.completeHUD() }
        model.dismissHUD = { [weak self] in self?.dismissHUD() }
        model.showShelf = { [weak self] in self?.openShelf() }
        model.pinShelf = { [weak self] in
            guard let self, let shelf = self.windows["shelf"], let frame = NSScreen.main?.visibleFrame else { return }
            shelf.setFrameOrigin(NSPoint(x: frame.maxX - shelf.frame.width - 12, y: frame.midY - shelf.frame.height / 2))
        }
        model.showTool = { [weak self] in self?.openTool() }
        let recovery = CommitJournal.launchRecovery()
        Task { [weak self] in
            defer { self?.model.endLaunchRecovery() }
            let notice: AppError
            do {
                let paths = try await recovery.value
                guard !paths.isEmpty else { return }
                notice = BatchCommit.warning(paths)
            } catch {
                notice = .engine("An interrupted conversion could not be checked. Its files were left in place.")
            }
            guard let self else { return }
            // Never overwrite a newer job's result with a late startup notice.
            if model.running || hudGeneration > 0 {
                present("recovery", title: "Interrupted conversion", activate: false) {
                    ScrollView { Text(notice.localizedDescription).textSelection(.enabled) }
                        .padding().frame(width: 420, height: 150)
                }
            } else {
                model.fail(notice)
                openHUD()
            }
        }
        model.showLibrary = { [weak self] in self?.openLibrary() }
        setupMenu()
        if !UserDefaults.standard.bool(forKey:"intro175") { openLibrary() }
    }
    private var mainWindow: LibraryWindow?
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? LibraryWindow, window === mainWindow else { return }
        mainWindow = nil
        NSApp.setActivationPolicy(.accessory)
    }
    func openLibrary() {
        if mainWindow == nil {
            let window = LibraryWindow(model: model, settings: openSettings, history: history)
            window.delegate = self
            mainWindow = window
        }
        NSApp.setActivationPolicy(.regular)
        mainWindow?.deminiaturize(nil)
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.running else { return .terminateNow }
        model.cancel()
        Task { [model] in
            await model.task?.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
    func applicationWillTerminate(_ notification: Notification) { gesture?.stop(); hudDismissal?.cancel() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if mainWindow != nil { openLibrary() }
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let logo: NSImage = MiracleTheme.logo
        let menuIcon = logo.copy() as? NSImage
        menuIcon?.size = NSSize(width: 21, height: 21)
        menuIcon?.isTemplate = false
        item.button?.image = menuIcon
        item.button?.setAccessibilityLabel("Miracle file converter")
        let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "Development"
        item.button?.toolTip = "Miracle • Build \(build)"
        let menu = NSMenu()
        func add(_ title: String, _ selector: Selector, key: String = "") {
            let row = NSMenuItem(title: title, action: selector, keyEquivalent: key); row.target = self; menu.addItem(row)
        }
        add("Open Miracle", #selector(welcome))
        menu.addItem(.separator())
        add("Choose File…", #selector(choose), key: "o")
        add("Float Shelf", #selector(shelf))
        add("Recent Jobs", #selector(history))
        add("Last Result…", #selector(lastResult))
        menu.addItem(.separator())
        add("Pause / Resume Shortcuts", #selector(pause))
        add("Settings…", #selector(settings), key: ",")
        menu.addItem(.separator())
        add("Toggle Full Screen", #selector(toggleLibraryFullscreen), key: "f")
        menu.items.last?.keyEquivalentModifierMask = [.control,.command]
        add("Close Window", #selector(closeWindow), key: "w")
        add("Quit miracle", #selector(quit), key: "q")
        item.menu = menu; statusItem = item
        let mainMenu = NSMenu()
        let appItem = NSMenuItem(); appItem.submenu = menu.copy() as? NSMenu; mainMenu.addItem(appItem)
        let edit = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editMenu = NSMenu(title: "Edit")
        for (title, action, key) in [("Cut", #selector(NSText.cut(_:)), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste(_:)), "v"), ("Select All", #selector(NSText.selectAll(_:)), "a")] {
            editMenu.addItem(withTitle: title, action: action, keyEquivalent: key)
        }
        edit.submenu = editMenu; mainMenu.addItem(edit); NSApp.mainMenu = mainMenu
    }
    private func present<V: View>(_ id: String, title: String, floating: Bool = false, activate: Bool = true, @ViewBuilder content: () -> V) {
        if let window = windows[id] {
            if activate { NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil) } else { window.orderFrontRegardless() }
            return
        }
        let window = FloatingHUDPanel()
        window.title = title
        window.host(content())
        windows[id] = window
        if activate { NSApp.activate(ignoringOtherApps: true); window.makeKeyAndOrderFront(nil) } else { window.orderFrontRegardless() }
    }
    func openSettings() { present("settings", title: "miracle Settings") { SettingsView(model: model, settings: model.settings) } }
    func openShelf() { present("shelf", title: "Float Shelf", floating: true) { ShelfView(model: model) } }
    func openHUD() {
        hudDismissal?.cancel(); hudGeneration += 1
        if windows["hud"] == nil {
            let panel = FloatingHUDPanel()
            panel.host(ProgressHUD(model: model), closeButton: false)
            windows["hud"] = panel
        }
        windows["hud"]?.level = model.running ? .floating : .normal
        windows["hud"]?.orderFrontRegardless()
    }
    func dismissHUD() {
        hudDismissal?.cancel(); hudGeneration += 1
        windows["hud"]?.orderOut(nil)
    }
    func completeHUD() {
        if let panel=windows["hud"] as? FloatingHUDPanel {
            panel.host(ProgressHUD(model:model),closeButton:false)
        }
        windows["hud"]?.level = .normal
        hudDismissal?.cancel()
        guard !model.failed else { return }
        let generation = hudGeneration
        hudDismissal = Task { [weak self] in
            try? await Task.sleep(for: self?.resultDismissDelay ?? .seconds(4))
            guard !Task.isCancelled, let self, self.hudGeneration == generation, !self.model.running else { return }
            self.windows["hud"]?.orderOut(nil)
        }
    }
    func openTool() {
        // Replace the content so each tool starts with fresh parameter state.
        windows["tool"]?.close(); windows.removeValue(forKey: "tool")
        present("tool", title: model.pendingOption?.title ?? "Edit image") {
            ToolPanel(model: model, close: { [weak self] in self?.windows["tool"]?.close() })
        }
    }
    @objc private func lastResult() { openHUD() }
    @objc private func closeWindow() {
        if let window = NSApp.keyWindow { window.close() } else { mainWindow?.close() }
    }
    @objc private func toggleLibraryFullscreen() { mainWindow?.toggleFullScreen(nil) }
    @objc private func welcome() { openLibrary() }
    @objc private func choose() { model.chooseFiles() }
    @objc private func shelf() { openShelf() }
    @objc private func settings() { openSettings() }
    @objc private func history() { present("history", title: "Recent Jobs") { HistoryView(model: model) } }
    @objc private func pause() { model.paused.toggle(); statusItem?.button?.appearsDisabled = model.paused }
    @objc private func quit() { NSApp.terminate(nil) }
}
