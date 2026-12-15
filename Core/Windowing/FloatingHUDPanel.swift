import SwiftUI

final class FloatingHUDPanel: NSPanel {
    // AppKit normally keeps windows below the menu bar.
    var pinsToDisplayTop = false
    var routesPresetKeys = false
    static let presetKey = Notification.Name("Miracle.PresetKey")
    override func sendEvent(_ event: NSEvent) {
        if routesPresetKeys, event.type == .keyDown,
           event.modifierFlags.intersection([.command,.option,.control]).isEmpty,
           [36,76,123,124,125,126].contains(event.keyCode) {
            NotificationCenter.default.post(name:Self.presetKey,object:self,userInfo:["code":event.keyCode])
            return
        }
        super.sendEvent(event)
    }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        pinsToDisplayTop ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { orderOut(nil) }
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless,.nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
        level = .floating
    }
    func host<V: View>(_ view: V, closeButton: Bool = true) {
        isMovableByWindowBackground = true
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let heading = title
        let surface = VStack(spacing: 0) {
            if closeButton {
                HStack {
                    Text(heading).font(.headline)
                    Spacer()
                    Button { [weak self] in self?.orderOut(nil) } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Close")
                }.padding(.horizontal,20).padding(.top,15)
            }
            view
        }.fixedSize().background(Glass(shape: shape, style: PresetStyle())).clipShape(shape)
            .shadow(color: .black.opacity(0.38), radius: 12,y: 5).padding(30)
            .foregroundStyle(MiracleTheme.text).tint(MiracleTheme.selected)
            .environment(\.colorScheme,.dark)
        let host = NSHostingView(rootView: surface)
        contentView = host
        setContentSize(host.fittingSize)
        center()
    }
}

struct Glass<S: Shape>: View {
    let shape: S
    let style: PresetStyle
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        shape.fill(.ultraThinMaterial)
            .overlay(shape.fill(Color(rgb: style.tint).opacity(opaque ? 1 : style.opacity)))
            .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.28),.white.opacity(0.10)], startPoint: .topLeading,endPoint: .bottomTrailing)))
    }
}
struct TrackingSurface<S: Shape>: View {
    let shape: S
    let style: PresetStyle
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        let colors = [style.active,style.active.opacity(0.94)]
        shape.fill(.white.opacity(0.065))
            .overlay(shape.fill(LinearGradient(colors: colors,startPoint: .topLeading,endPoint: .bottomTrailing)).opacity(active ? 1 : 0))
            .overlay(shape.stroke(LinearGradient(colors: [.white.opacity(0.28),style.active.opacity(active ? style.border : 0.08),.white.opacity(0.1)],startPoint: .topLeading,endPoint: .bottomTrailing),lineWidth: 1))
            .shadow(color: style.active.opacity(active ? style.glow : 0),radius: active ? style.glow*10 : 0)
            .animation(reduced ? nil : .spring(response: 0.22,dampingFraction: 0.84),value: active)
    }
}
extension View {
    @ViewBuilder func presetFocusAppearance() -> some View {
        if #available(macOS 14, *) { self.focusEffectDisabled() }
        else { self }
    }
}

struct NotchPocket: Shape {
    var radius: CGFloat = 24
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height, r = min(radius,h/2,w/5), e = min(10,h/3)
        var p = Path()
        p.move(to: .zero)
        p.addQuadCurve(to: CGPoint(x:e,y:e),control: CGPoint(x:e,y:0))
        p.addLine(to: CGPoint(x:e,y:h-r))
        p.addCurve(to: CGPoint(x:e+r,y:h),control1: CGPoint(x:e,y:h-r*0.3),control2: CGPoint(x:e+r*0.3,y:h))
        p.addLine(to: CGPoint(x:w-e-r,y:h))
        p.addCurve(to: CGPoint(x:w-e,y:h-r),control1: CGPoint(x:w-e-r*0.3,y:h),control2: CGPoint(x:w-e,y:h-r*0.3))
        p.addLine(to: CGPoint(x:w-e,y:e))
        p.addQuadCurve(to: CGPoint(x:w,y:0),control: CGPoint(x:w-e,y:0))
        p.closeSubpath()
        return p
    }
}
