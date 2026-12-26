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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    private var size: Double { style.outer*2+16 }
    var body: some View {
        ZStack {
            Glass(shape: Circle(),style: style).opacity(reduceTransparency || style.opacity==1 ? 1 : 0.5)
            ForEach(Array(options.enumerated()),id: \.element.id) { i, option in
                let wedge = WheelSector(index: i,count: options.count,hub: style.inner)
                let selected = option.id == active
                let angle = 2 * Double.pi * Double(i)/Double(options.count) - Double.pi/2
                let distance = (style.inner+style.outer)/2
                Button { select(option) } label: {
                    TrackingSurface(shape: wedge,style: style,active: selected)
                        .overlay {
                            VStack(spacing: 4) {
                                Image(systemName: option.symbol).font(.system(size: 18))
                                Text(option.title).font(.system(size: 11,weight: .medium)).lineLimit(2)
                                    .multilineTextAlignment(.center).minimumScaleFactor(0.72)
                            }.foregroundStyle(selected ? style.onActive : .white.opacity(style.contrast))
                                .frame(width: min(78,distance*5/Double(options.count)))
                                .position(x: size/2+cos(angle)*distance,y: size/2+sin(angle)*distance)
                        }.contentShape(wedge)
                }.buttonStyle(.plain).contentShape(wedge).accessibilityLabel(option.title).help(option.unavailableReason ?? option.note ?? option.title)
            }
            Button(action: hub) {
                VStack(spacing: 2) {
                    Image(nsImage: MiracleTheme.logo)
                        .resizable().scaledToFit().frame(width: 30, height: 30).accessibilityHidden(true)
                    Text(hubText).font(.caption).lineLimit(1)
                }.frame(width: style.inner*2-6,height: style.inner*2-6)
                    .background(.black.opacity(0.45),in: Circle()).contentShape(Circle())
            }.buttonStyle(.plain)
        }.frame(width: size,height: size)
        .onContinuousHover { phase in
            if case let .active(point) = phase {
                hovered = WheelHitTesting.index(at: point,count: options.count,size: size,hub: style.inner).map { options[$0].id }
            } else { hovered = nil }
        }
        .onDrop(of: [.fileURL],delegate: WheelDropDelegate(options: options,hovered: $hovered,size: size,hub: style.inner,drop: drop))
    }
}
