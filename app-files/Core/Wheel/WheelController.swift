import SwiftUI
import Combine

@MainActor final class WheelController: NSObject {
    private var transient = false
    private var panel: FloatingHUDPanel?
    private var idle: FloatingHUDPanel?
    private unowned let model: AppModel
    private var observations = Set<AnyCancellable>()
    init(model: AppModel) {
        self.model = model
        super.init()
        NotificationCenter.default.addObserver(self,selector: #selector(refresh),name: NSApplication.didChangeScreenParametersNotification,object: nil)
        model.settings.$preset.combineLatest(model.$paused,model.presets.$styles)
            .sink { [weak self] _ in DispatchQueue.main.async { self?.refresh() } }.store(in: &observations)
    }
    @objc func refresh() {
        hide()
        idle?.orderOut(nil); idle = nil
        guard !model.paused, model.settings.preset == .notch, let screen = NSScreen.main else { return }
        let g = NotchGeometryProvider(screen)
        let island = FloatingHUDPanel()
        island.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue+1)
        island.pinsToDisplayTop = true
        island.ignoresMouseEvents = g.hardware
        let accent = model.presets.style(.notch).active
        let content = ZStack {
            if g.hardware { NotchPocket().fill(.black) }
            else { Capsule(style: .continuous).fill(.black) }
            if !g.hardware { Label("Miracle",systemImage: "tray.and.arrow.down").font(.caption).foregroundStyle(accent) }
        }.frame(width: g.rect.width,height: g.rect.height)
            .onTapGesture { [weak self] in self?.model.chooseFiles() }
            .onDrop(of: [.fileURL],isTargeted:nil) { [weak self] providers in
                receiveFiles(providers) { [weak self] urls in
                    self?.model.selected = urls; self?.show(at: NSEvent.mouseLocation,drag:false)
                }
                return true
            }
        let idleHost = NSHostingView(rootView: content.ignoresSafeArea())
        if #available(macOS 13.3, *) { idleHost.safeAreaRegions = [] }
        island.contentView = idleHost
        island.setFrame(g.rect,display:true)
        island.orderFrontRegardless(); idle = island
    }
    var visible: Bool { panel?.isVisible == true }
    func retainDrop() {
        transient = false
        panel?.makeKeyAndOrderFront(nil)
    }
    func endDrag() {
        guard transient, let original = panel else { return }
        DispatchQueue.main.asyncAfter(deadline: .now()+0.28) { [weak self,weak original] in
            if let self, self.transient, self.panel === original { self.hide() }
        }
    }
    static func presentation(_ preset:InteractionPreset,shiftRequested:Bool)->InteractionPreset {
        preset == .wheel && !shiftRequested ? .bento : preset
    }
    func show(at point: NSPoint, drag: Bool, shiftRequested:Bool = false, initialMode:WheelMode = .convert) {
        guard !model.paused,!model.running,let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        hide()
        model.mode = initialMode
        let preset: InteractionPreset = drag && shiftRequested ? .wheel : Self.presentation(model.settings.preset,shiftRequested:shiftRequested)
        if preset == .shelf && !model.shelf.isEmpty {
            var seen = Set<URL>()
            model.selected = (model.shelf + model.selected).filter { seen.insert($0).inserted }
        }
        var style = model.presets.style(preset)
        if preset == .wheel {
            style.scale=model.settings.wheel.scale
            if model.settings.wheel.solid { style.opacity=1 }
        }
        let geometry = NotchGeometryProvider(screen)
        let notch = preset == .notch
        let hardware = notch && geometry.hardware
        let panel = FloatingHUDPanel()
        panel.routesPresetKeys = preset != .command
        let pad: CGFloat = 30
        var view = PresetPanel(model: model,preset: preset,style: style,hardware: hardware) { [weak self] in self?.hide() }
        var size = NSHostingView(rootView: view.fixedSize()).fittingSize
        // Allow format submenus and larger subsequent batches to grow without clipping.
        switch preset {
        case .bar,.shelf: size.width = max(size.width,preset == .bar ? 620 : 730)
        case .command: size.height = max(size.height,90 + style.slots * (40 + style.gap))
        case .bento,.notch: size.height = max(size.height,preset == .bento ? 310 : 260)
        case .wheel: break
        }
        let scale = min(style.scale,(screen.visibleFrame.width-2*pad)/size.width,(screen.visibleFrame.height-2*pad)/size.height)
        let bounds = screen.visibleFrame
        let scaled = CGSize(width: ceil(size.width*scale), height: ceil(size.height*scale))
        let frame: CGRect
        if notch {
            panel.pinsToDisplayTop = true
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue+1)
            frame = geometry.expandedFrame(content: scaled, shadow: pad)
            if hardware { view.cameraClearance = geometry.rect.height / scale }
        } else {
            let w = scaled.width + 2*pad, h = scaled.height + 2*pad
            frame = CGRect(x: max(bounds.minX,min(point.x-w/2,bounds.maxX-w)),
                           y: max(bounds.minY,min(point.y-h/2,bounds.maxY-h)),width:w,height:h)
        }
        let topPadding: CGFloat = hardware ? 0 : pad
        let host = PresetHostingView(rootView: view.fixedSize()
            .scaleEffect(scale,anchor:notch ? .top : .center)
            .frame(width: scaled.width,height: frame.height-pad-topPadding,alignment:notch ? .top : .center)
            .shadow(color: .black.opacity(0.4),radius: 11,y: 5)
            .padding([.horizontal,.bottom],pad).padding(.top,topPadding)
            .ignoresSafeArea())
        host.focusRingType = .none
        host.sizingOptions = []
        if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
        panel.contentView = host
        panel.setFrame(frame,display:true)
        transient = drag
        if drag {
            Task { @MainActor [weak self, weak panel] in
                while let panel, self?.panel === panel, self?.transient == true {
                    if NSEvent.pressedMouseButtons & 1 == 0 { self?.endDrag(); break }
                    try? await Task.sleep(for:.milliseconds(60))
                }
            }
        }
        self.panel = panel
        if drag { panel.orderFrontRegardless() } else { panel.makeKeyAndOrderFront(nil) }
    }
    func hide() {
        transient = false
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
    }
}

final class PresetHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var focusRingMaskBounds: NSRect { .zero }
    override func drawFocusRingMask() {}
}
