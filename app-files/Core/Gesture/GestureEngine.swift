import AppKit

@MainActor final class GestureEngine {
    private var monitors: [Any] = []
    private let model: AppModel
    static let events: NSEvent.EventTypeMask = [.flagsChanged,.keyDown,.leftMouseDown,.leftMouseUp]
    private var dragBaseline: Int?
    private var shifted = false
    init(model: AppModel) { self.model = model }
    func start() {
        let mask = Self.events
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask,handler: { [weak self] event in
            MainActor.assumeIsolated { _ = self?.handle(event,local:false) }
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask,handler: { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event,local:true) == true } ? nil : event
        }) { monitors.append(local) }
    }
    func stop() { monitors.forEach { NSEvent.removeMonitor($0) }; monitors.removeAll() }
    // Switch on the press edge only. Releasing a shortcut must not change the selection.
    static func modeForPress(_ key:UInt16, flags:NSEvent.ModifierFlags) -> WheelMode? {
        switch key {
        case 55,54: return flags.contains(.command) ? .tools : nil
        case 59,62: return flags.contains(.control) ? .actions : nil
        case 56,60: return flags.contains(.shift) ? .convert : nil
        default: return nil
        }
    }
    nonisolated static func startsShiftShortcut(_ key: UInt16, flags: NSEvent.ModifierFlags, wasShifted: Bool) -> Bool {
        (key == 56 || key == 60) && flags == .shift && !wasShifted
    }
    nonisolated static func canOpenWheel(freshShift: Bool, mouseDown: Bool, baseline: Int?, generation: Int) -> Bool {
        guard let baseline else { return false }
        return freshShift && mouseDown && generation != baseline
    }
    private func mapped(_ code:UInt16,_ flags:NSEvent.ModifierFlags)->WheelMode? {
        let key:DragKey
        switch code {
        case 55,54: key = .command
        case 59,62: key = .control
        case 56,60: key = .shift
        case 58,61: key = .option
        default:return nil
        }
        guard flags == ([DragKey.shift:NSEvent.ModifierFlags.shift,.control:.control,.option:.option,.command:.command][key] ?? []) else {return nil}
        return WheelMode.allCases.first{model.settings.wheel.key($0)==key}
    }
    private func handle(_ event: NSEvent,local: Bool) -> Bool {
        // A previous Finder drag can leave file URLs on the pasteboard.
        if event.type == .leftMouseDown {
            dragBaseline = NSPasteboard(name: .drag).changeCount
            shifted = event.modifierFlags.contains(.shift)
            return false
        }
        if event.type == .leftMouseUp { dragBaseline = nil; return false }
        let wheel = model.wheelController
        let flags = event.modifierFlags.intersection([.shift,.command,.option,.control])
        let wasShifted = shifted
        if event.type == .flagsChanged { shifted = flags.contains(.shift) }
        guard !model.paused,!model.running else { return false }
        if event.type == .keyDown {
            if event.keyCode == 53, wheel?.visible == true { wheel?.hide(); return true }
            guard !event.isARepeat,local || NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return false }
            let preset: InteractionPreset
            switch (event.keyCode,flags) {
            case (49,.option): preset = .bar
            case (20,.command): preset = .bento
            case (21,.command): preset = .notch
            case (23,.command): preset = .shelf
            case (49,[.command,.shift]): preset = .command
            default: return false
            }
            if preset == .shelf && !model.shelf.isEmpty { model.selected = model.shelf }
            if model.settings.preset != preset { model.settings.preset = preset }
            DispatchQueue.main.async { [weak self] in self?.summon(local: local) }
            return true
        }
        if wheel?.visible == true {
            if let mode = mapped(event.keyCode, flags), mode != model.mode { model.mode = mode }
            return false
        }
        let board = NSPasteboard(name: .drag)
        guard Self.canOpenWheel(
            freshShift: Self.startsShiftShortcut(event.keyCode, flags: flags, wasShifted: wasShifted),
            mouseDown: NSEvent.pressedMouseButtons & 1 != 0,
            baseline: dragBaseline, generation: board.changeCount
        ), let urls = board.readObjects(forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else { return false }
        model.selected = urls
        wheel?.show(at: NSEvent.mouseLocation, drag: true, shiftRequested: true,
                    initialMode: mapped(event.keyCode, flags) ?? .convert)
        return false
    }
    private func summon(local: Bool) {
        do {
            if !local { model.selected = try FinderSelection.read() }
            model.mode = .convert
            if model.selected.isEmpty && model.settings.preset != .shelf && model.settings.preset != .wheel { model.chooseFiles() }
            else { model.wheelController?.show(at:NSEvent.mouseLocation,drag:false) }
        } catch { model.fail(error); model.showHUD?() }
    }
}
