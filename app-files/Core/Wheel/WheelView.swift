import SwiftUI
import AppKit

extension WheelMode {
    var color: Color { MiracleTheme.selected }
}

/// File promises are read asynchronously and restored to their original selection order.
@MainActor func receiveFiles(_ providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) {
    Task { @MainActor in
        var urls: [URL] = []
        for provider in providers {
            let url: URL? = await withCheckedContinuation { continuation in
                provider.loadItem(forTypeIdentifier: "public.file-url", options: nil) { item, _ in
                    if let data = item as? Data { continuation.resume(returning: URL(dataRepresentation: data, relativeTo: nil)) }
                    else if let url = item as? URL { continuation.resume(returning: url) }
                    else { continuation.resume(returning: nil) }
                }
            }
            if let url, url.isFileURL { urls.append(url) }
        }
        if !urls.isEmpty { completion(urls) }
    }
}

struct WheelView: View {
    let options: [FileOption]
    let style: PresetStyle
    @Binding var hovered: String?
    let active: String?
    let select: (FileOption) -> Void
    let drop: ([NSItemProvider],FileOption) -> Void
    let hub: () -> Void
    let hubText: String
    var files: [URL] = []
    @State private var idleSize = ""

    nonisolated static func sizeLabel(_ urls: [URL]) -> String {
        guard !urls.isEmpty else { return "" }
        var total: Int64 = 0
        for url in urls {
            guard !Task.isCancelled,
                  let values = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
                  values.isRegularFile == true, let bytes = values.fileSize else { return "" }
            total += Int64(bytes)
        }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var dragging = false
    private var dimming: Double { opaque ? 0 : contrast == .increased ? 0.6 : 0.32 }
    private var size: Double { style.outer*2+16 }
    var body: some View {
        ZStack {
            // One standard material diffuses the backdrop before the glass refracts it.
            ContentSurface(shape: Circle()).padding(4).allowsHitTesting(false)
            ZStack {
                ForEach(options.indices, id: \.self) { index in
                    MiracleSurface(shape: WheelSector(index: index, count: options.count, hub: style.inner))
                }
            }.glassGroup().allowsHitTesting(false)
            ForEach(Array(options.enumerated()),id: \.element.id) { i, option in
                let wedge = WheelSector(index: i,count: options.count,hub: style.inner)
                let selected = option.id == active
                let angle = 2 * Double.pi * Double(i)/Double(options.count) - Double.pi/2
                let distance = (style.inner+style.outer)/2
                Button { select(option) } label: {
                    wedge.fill(selected ? Color.white : .black.opacity(dimming))
                        .overlay {
                            VStack(spacing: 4) {
                                Text(option.title).font(.system(size: 14,weight: .semibold)).lineLimit(2)
                                    .multilineTextAlignment(.center).minimumScaleFactor(0.72)
                            }.foregroundStyle(selected ? Color.black : .white)
                                .shadow(color: selected ? .clear : .black.opacity(0.65),radius: 2)
                                .frame(width: min(78,distance*5/Double(options.count)))
                                .position(x: size/2+cos(angle)*distance,y: size/2+sin(angle)*distance)
                        }.contentShape(wedge)
                        .animation(reduced ? nil : .easeInOut(duration: 0.15), value: selected)
                }.buttonStyle(.plain).contentShape(wedge).accessibilityLabel(option.title).help(option.unavailableReason ?? option.note ?? option.title)
            }
            Button(action: hub) {
                Text(options.first { $0.id == hovered }?.title ?? idleSize)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.55)
                    .frame(width: style.inner*2-8, height: 34)
                    .foregroundStyle(.white)
                    .frame(width: style.inner*2-6, height: style.inner*2-6)
                    .background(ContentSurface(shape: Circle()))
                    .frame(width: style.inner*2, height: style.inner*2)
                    .contentShape(Circle())
            }.buttonStyle(.plain).accessibilityLabel(hubText)
        }
        .frame(width: size, height: size)
        .task(id: files) {
            idleSize = ""
            let inputs = files
            let work = Task.detached(priority: .userInitiated) { Self.sizeLabel(inputs) }
            let label = await withTaskCancellationHandler(operation: { await work.value }, onCancel: { work.cancel() })
            if !Task.isCancelled { idleSize = label }
        }
        .onContinuousHover { phase in
            guard !dragging else { return }
            if case let .active(point) = phase {
                hovered = WheelHitTesting.index(at: point,count: options.count,size: size,hub: style.inner).map { options[$0].id }
            } else { hovered = nil }
        }
        .overlay {
            WheelFileTarget(options: options, hovered: $hovered, dragging: $dragging,
                            size: size, hub: style.inner, drop: drop)
                .accessibilityHidden(true)
        }
    }
}
