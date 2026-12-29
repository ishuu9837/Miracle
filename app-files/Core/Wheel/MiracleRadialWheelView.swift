import SwiftUI

public enum MiracleTool: String, CaseIterable, Sendable {
    case compress = "Compress", metadata = "Metadata", edit = "Edit", annotate = "Annotate"
    case addBackground = "Add BG", crop = "Crop", resize = "Resize", redact = "Redact"

    fileprivate var artwork: (symbol: String, radius: CGFloat) {
        switch self {
        case .compress: ("arrow.down.and.line.horizontal.and.arrow.up", 77)
        case .metadata: ("info.circle", 74)
        case .edit: ("pencil", 72)
        case .annotate: ("signature", 74)
        case .addBackground: ("photo.on.rectangle", 74)
        case .crop: ("crop", 73)
        case .resize: ("arrow.up.right.and.arrow.down.left", 72)
        case .redact: ("shield.lefthalf.filled", 73)
        }
    }
}

public struct MiracleRadialWheelView: View {
    private let size: CGFloat
    private let showOuterRing: Bool
    private let onSelect: (MiracleTool) -> Void
    private let onDismiss: () -> Void
    @FocusState private var focused: Bool
    @State private var keyboardIndex: Int?
    @State private var cursor: CGPoint?


    public init(size: CGFloat = 300, showOuterRing: Bool = true,
                onSelect: @escaping (MiracleTool) -> Void, onDismiss: @escaping () -> Void) {
        self.size = size
        self.showOuterRing = showOuterRing
        self.onSelect = onSelect
        self.onDismiss = onDismiss
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            XSFace(items: MiracleTool.allCases.map { XSItem(title: $0.rawValue, symbol: $0.artwork.symbol) },
                   showOuterRing: showOuterRing, activeIndex: focused ? keyboardIndex : nil,
                   cursor: cursor, hubLabel: "", hubAction: "Dismiss wheel",
                   select: { onSelect(MiracleTool.allCases[$0]) }, dismiss: onDismiss)
            .onContinuousHover { phase in
                if case let .active(point) = phase {
                    cursor = point
                    keyboardIndex = nil
                } else { cursor = nil }
            }
            .scaleEffect(side / 300)
            .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
        }
        .frame(width: size, height: size)
        .focusable()
        .focused($focused)
        .onAppear { focused = true }
        .onChange(of: focused) { hasFocus in
            if !hasFocus { keyboardIndex = nil }
        }
        .onMoveCommand { direction in
            let step = direction == .up || direction == .left ? -1 : 1
            let count = MiracleTool.allCases.count
            let start = keyboardIndex ?? (step > 0 ? -1 : 0)
            keyboardIndex = (start + step + count) % count
            cursor = nil
        }
        .onExitCommand(perform: onDismiss)
        .background {
            if focused {
                ForEach(0..<2, id: \.self) { i in
                    Button("") { onSelect(MiracleTool.allCases[keyboardIndex ?? 0]) }
                        .keyboardShortcut(i == 0 ? .return : .space, modifiers: [])
                        .opacity(0).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
        }
    }

}

struct XSItem {
    let title: String
    let symbol: String
    var help: String? = nil
    var artwork: (symbol: String, radius: CGFloat) {
        MiracleTool(rawValue: title)?.artwork ?? (symbol, 73)
    }
}

struct XSFace: View {
    let items: [XSItem]
    let showOuterRing: Bool
    let activeIndex: Int?
    let cursor: CGPoint?
    let hubLabel: String
    let hubAction: String
    let select: (Int) -> Void
    let dismiss: () -> Void
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.colorSchemeContrast) private var contrast
    private var strong: Bool { contrast == .increased }
    var body: some View {
        ZStack {
            if showOuterRing {
                Circle().stroke(Color.gray.opacity(strong ? 0.85 : 0.45), lineWidth: strong ? 1.2 : 0.6)
                    .frame(width: 219, height: 219).allowsHitTesting(false)
            }
            if #available(macOS 26, *), !opaque {
                GlassEffectContainer(spacing: 0) {
                    ZStack {
                        ForEach(0..<items.count, id: \.self) { index in
                            let wedge = FilletedAnnularSector(index: index, count: items.count)
                            glass(wedge)
                        }
                        glass(Circle()).frame(width: 54, height: 54)
                    }.frame(width: 300, height: 300)
                }.allowsHitTesting(false)
            }
            controls
        }
        .frame(width: 300, height: 300)
    }

    @available(macOS 26, *)
    private func glass<S: Shape>(_ shape: S) -> some View {
        Color.clear.glassEffect(reduced ? .clear : .clear.interactive(), in: shape)
            .clipShape(shape)
    }

    private var controls: some View {
        ZStack {
            ForEach(Array(items.enumerated()), id: \.offset) { index, tool in
                let wedge = FilletedAnnularSector(index: index, count: items.count)
                let angle = CGFloat(index) * 2 * .pi / CGFloat(items.count) - .pi / 2
                let art = tool.artwork
                let active = (activeIndex == index) ||
                    (cursor.map { wedge.path(in: CGRect(x: 0, y: 0, width: 300, height: 300)).contains($0) } ?? false)
                Button { select(index) } label: {
                    surface(wedge, active: active)
                        .overlay {
                            VStack(spacing: 3) {
                                Image(systemName: art.symbol).font(.system(size: 13, weight: .medium))
                                Text(tool.title).font(.system(size: 8.4, weight: .semibold))
                                    .lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.72)
                                    .frame(width: items.count > 8 ? 38 : 48)
                            }
                            .foregroundStyle(.white.opacity(strong || active ? 1 : 0.96))
                            .scaleEffect(active && !reduced ? 1.04 : 1)
                            .position(x: 150 + art.radius*cos(angle), y: 150 + art.radius*sin(angle))
                        }
                        .clipShape(wedge).contentShape(wedge)
                        .animation(reduced ? nil : .easeInOut(duration: 0.15), value: active)
                }
                .buttonStyle(.plain).contentShape(wedge)
                .accessibilityLabel(tool.title == "Add BG" ? "Add background" : tool.title)
                .help(tool.help ?? tool.title)
                .accessibilityAddTraits(.isButton)
            }
            Button(action: dismiss) {
                surface(Circle(), active: false)
                    .frame(width: 54, height: 54)
                    .overlay {
                        if hubLabel.isEmpty {
                            MiracleHubStar().fill(.white).frame(width: 25.6, height: 25.6)
                        } else {
                            Text(hubLabel).font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundStyle(.white).lineLimit(2).minimumScaleFactor(0.7)
                                .multilineTextAlignment(.center).frame(width: 46)
                        }
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(.plain).contentShape(Circle())
            .accessibilityLabel(hubAction).accessibilityValue(hubLabel).accessibilityAddTraits(.isButton)
        }.frame(width: 300, height: 300)
    }

    private func surface<S: Shape>(_ shape: S, active: Bool) -> some View {
        ZStack {
            if opaque {
                shape.fill(Color(white: active ? 0.25 : 0.12))
            } else if #available(macOS 26, *) {
                Color.clear
            } else {
                shape.fill(.ultraThinMaterial)
            }
            if !opaque { shape.fill(.black.opacity(strong ? 0.78 : 0.58)) }
            if active {
                shape.fill(.white.opacity(0.09))
                if let cursor {
                    RadialGradient(colors: [.white.opacity(0.17), .clear],
                                   center: UnitPoint(x: cursor.x / 300, y: cursor.y / 300),
                                   startRadius: 0, endRadius: 44)
                }
            }
            shape.stroke(.white.opacity(active || strong ? 0.96 : 0.47),
                         lineWidth: strong || active ? 3 : 1.4)
        }.clipShape(shape)
    }
}

#Preview("XS · Light") {
    MiracleRadialWheelView(onSelect: { _ in }, onDismiss: {}).background(.white)
}
#Preview("XS · Dark") {
    MiracleRadialWheelView(size: 420, onSelect: { _ in }, onDismiss: {})
        .background(LinearGradient(colors: [.black, .indigo], startPoint: .topLeading, endPoint: .bottomTrailing))
}
