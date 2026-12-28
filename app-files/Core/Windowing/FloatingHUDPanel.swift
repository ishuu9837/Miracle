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
        }.fixedSize().background(ContentSurface(shape: shape)).clipShape(shape)
            .shadow(color: .black.opacity(0.38), radius: 12,y: 5).padding(30)
            .foregroundStyle(MiracleTheme.text).tint(MiracleTheme.selected)
            .environment(\.colorScheme,.dark)
        let host = NSHostingView(rootView: surface)
        contentView = host
        setContentSize(host.fittingSize)
        center()
    }
}

// Content never refracts the controls or text beneath it.
struct ContentSurface<S: Shape>: View {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Group {
            if opaque { shape.fill(Color(nsColor: .controlBackgroundColor)) }
            else { shape.fill(.regularMaterial) }
        }
        .overlay { if contrast == .increased { shape.stroke(.primary, lineWidth: 1.5) } }
        .allowsHitTesting(false)
    }
}

// Reserve glass for navigation and individual controls.
struct MiracleSurface<S: Shape>: View {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        Group {
            if opaque {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else if #available(macOS 26, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                shape.fill(.regularMaterial)
            }
        }
        .overlay {
            if contrast == .increased { shape.stroke(.primary, lineWidth: 1.5) }
        }
        .allowsHitTesting(false)
    }
}

extension View {
    func materialPanel(_ radius: CGFloat = 16) -> some View {
        background(ContentSurface(shape: RoundedRectangle(cornerRadius: radius, style: .continuous)))
    }
    @ViewBuilder func glassSelection(_ namespace: Namespace.ID, selected: Bool) -> some View {
        if !selected { self }
        else if #available(macOS 26, *) {
            glassEffect(.regular, in: Capsule()).glassEffectID("selection", in: namespace)
        } else {
            background(.regularMaterial, in: Capsule())
        }
    }
    @ViewBuilder func glassGroup() -> some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 0) { self }
        } else { self }
    }
    @ViewBuilder func glassControl() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(MiracleControlStyle())
        } else {
            buttonStyle(.bordered)
        }
    }
}

@available(macOS 26, *)
private struct MiracleControlStyle: ButtonStyle {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.system(size: 13, weight: .medium))
            .padding(.horizontal, 12).frame(minHeight: 32)
            .contentShape(Capsule())
            .opacity(enabled ? configuration.isPressed ? 0.76 : 1 : 0.5)
        if opaque {
            label.foregroundStyle(.primary).background(MiracleSurface(shape: Capsule()))
        } else {
            label.foregroundStyle(.white)
                .glassEffect(reduced ? .regular : .regular.interactive(), in: Capsule())
                .overlay {
                    if contrast == .increased { Capsule().stroke(.white, lineWidth: 1.5) }
                }
        }
    }
}

struct TrackingSurface<S: Shape>: View {
    let shape: S
    let style: PresetStyle
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        MiracleSurface(shape: shape)
            .overlay(shape.fill(style.active).opacity(active ? 1 : 0))
            .animation(reduced ? nil : .easeInOut(duration: 0.11), value: active)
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
