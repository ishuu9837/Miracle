import AppKit

@MainActor final class GestureEngine {
    private var monitors: [Any] = []
    private let model: AppModel
    static let events: NSEvent.EventTypeMask = [.flagsChanged,.keyDown]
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
    private func handle(_ event: NSEvent,local: Bool) -> Bool {
        let wheel = model.wheelController
        guard !model.paused,!model.running else { return false }
        let flags = event.modifierFlags.intersection([.shift,.command,.option,.control])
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
        if event.type == .flagsChanged {
            defer { shifted = flags.contains(.shift) }
            if wheel?.visible == true {
                if let mode = Self.modeForPress(event.keyCode,flags:flags), mode != model.mode {
                    model.mode = mode
                }
                return false
            }
            if flags == .shift, !shifted, !local, NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" {
                summon(local:false,shiftRequested:true)
            }
        }
        return false
    }
    private func summon(local: Bool,shiftRequested:Bool = false) {
        do {
            if !local { model.selected = try FinderSelection.read() }
            model.mode = .convert
            if model.selected.isEmpty && model.settings.preset != .shelf && model.settings.preset != .wheel { model.chooseFiles() }
            else { model.wheelController?.show(at:NSEvent.mouseLocation,drag:false,shiftRequested:shiftRequested) }
        } catch { model.fail(error); model.showHUD?() }
    }
}
