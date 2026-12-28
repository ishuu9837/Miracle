import SwiftUI
import AppKit
import Combine
import CoreText

@main struct MiracleApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene { Settings { EmptyView() } }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    let model = AppModel()
    private var menuObserver:AnyCancellable?
    private var statusItem: NSStatusItem?
    private var gesture: GestureEngine?
    private var windows: [String: NSWindow] = [:]
    private var hudDismissal: Task<Void, Never>?
    private var hudGeneration = 0
    var resultDismissDelay: Duration = .seconds(4)
    var resultVisible: Bool { windows["hud"]?.isVisible == true }
    var resultWindowLevel: NSWindow.Level? { windows["hud"]?.level }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.registerFonts()
        NSApp.servicesProvider=self
        model.beginLaunchRecovery()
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
        menuObserver = model.settings.$wheel.map(\.menu).removeDuplicates()
            .combineLatest(model.settings.$showInDock.removeDuplicates())
            .sink { [weak self] menu, dock in
                self?.statusItem?.isVisible = menu
                NSApp.setActivationPolicy(dock ? .regular : .accessory)
            }
        let defaults=UserDefaults.standard
        let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "2.0.5"
        let previous=defaults.string(forKey:"lastRunVersion")
        model.showIntro = !defaults.bool(forKey:"intro200")
        model.showChanges = !model.showIntro && previous != nil && previous != version && model.settings.wheel.whatsNew
        defaults.set(version,forKey:"lastRunVersion")
        if model.showIntro || model.showChanges { openLibrary() }
        else if !model.settings.wheel.menu && !model.settings.showInDock { openSettings() }
    }
    private var mainWindow: LibraryWindow?
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? LibraryWindow, window === mainWindow else { return }
        mainWindow = nil
    }
    func openLibrary() {
        if mainWindow == nil {
            let window = LibraryWindow(model: model, settings: openSettings, history: history)
            window.delegate = self
            mainWindow = window
        }
        mainWindow?.deminiaturize(nil)
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model.batchSession.stopWatching()
        guard model.running || model.batchSession.busy else { return .terminateNow }
        let batch=model.batchSession.task
        batch?.cancel()
        model.cancel()
        Task { [model] in
            await batch?.value
            await model.task?.value
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
    func applicationWillTerminate(_ notification: Notification) { gesture?.stop(); hudDismissal?.cancel() }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openLibrary()
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    static func registerFonts() {
        #if SWIFT_PACKAGE
        let bundle=Bundle.module
        #else
        let bundle=Bundle.main
        #endif
        for font in ["manrope","doto"] {
            if let url=bundle.url(forResource:font,withExtension:"ttf",subdirectory:"Fonts") {
                CTFontManagerRegisterFontsForURL(url as CFURL,.process,nil)
            }
        }
    }
    static func templateIcon()->NSImage {
        let size=NSSize(width:18,height:18)
        let icon=NSImage(size:size)
        for scale in [1,2] {
            guard let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:18*scale,pixelsHigh:18*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
                  let ctx=NSGraphicsContext(bitmapImageRep:bitmap)?.cgContext else {continue}
            ctx.translateBy(x:0,y:CGFloat(18*scale));ctx.scaleBy(x:CGFloat(scale),y:-CGFloat(scale))
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.addPath(MiracleSpark().path(in:CGRect(origin:.zero,size:size)).cgPath);ctx.fillPath()
            bitmap.size=size;icon.addRepresentation(bitmap)
        }
        icon.isTemplate=true
        return icon
    }
    func showFiles(_ urls:[URL]) {
        guard !urls.isEmpty else {return}
        model.incoming=urls
        openLibrary()
    }
    @objc func openMiracleFiles(_ pasteboard:NSPasteboard,userData:String?,error:AutoreleasingUnsafeMutablePointer<NSString?>) {
        let urls=MenuFileDrop.files(pasteboard)
        guard !urls.isEmpty else {error.pointee="Choose files in Finder.";return}
        showFiles(urls)
    }
    private func setupMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button=item.button {
            button.image=Self.templateIcon()
            let drop=MenuFileDrop(frame:button.bounds)
            drop.autoresizingMask=[.width,.height]
            drop.registerForDraggedTypes([.fileURL])
            drop.receive={ [weak self] urls in self?.showFiles(urls) }
            button.addSubview(drop)
        }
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
    func openSettings() {
        if let panel=windows["settings"] {NSApp.activate(ignoringOtherApps:true);panel.makeKeyAndOrderFront(nil);return}
        let panel=FloatingHUDPanel()
        panel.host(SettingsView(model:model,settings:model.settings,done:{[weak panel] in panel?.orderOut(nil)}),closeButton:false)
        windows["settings"]=panel
        NSApp.activate(ignoringOtherApps:true);panel.makeKeyAndOrderFront(nil)
    }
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

@MainActor final class MenuFileDrop:NSView {
    var receive:(([URL])->Void)?
    override func mouseDown(with event:NSEvent){(superview as? NSButton)?.performClick(nil)}
    override func rightMouseDown(with event:NSEvent){mouseDown(with:event)}
    static func files(_ board:NSPasteboard)->[URL] {
        if let urls=board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL], !urls.isEmpty {return urls}
        let paths=board.propertyList(forType:.init("NSFilenamesPboardType")) as? [String] ?? []
        return paths.filter{$0.hasPrefix("/")}.map{URL(fileURLWithPath:$0)}
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation {Self.files(sender.draggingPasteboard).isEmpty ? []:.copy}
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        let urls=Self.files(sender.draggingPasteboard)
        guard !urls.isEmpty else {return false}
        receive?(urls);return true
    }
}
