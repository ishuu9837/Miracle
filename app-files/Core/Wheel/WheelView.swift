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

    @State private var dragging = false
    @State private var cursor: CGPoint?
    static let side: CGFloat = 224

    var body: some View {
        let index = options.firstIndex { $0.id == active }
        XSFace(items: options.map(\.wheelItem),
               showOuterRing: true, activeIndex: index, cursor: cursor,
               hubLabel: index.map { options[$0].title } ?? idleSize, hubAction: hubText,
               select: { select(options[$0]) }, dismiss: hub)
        .frame(width: Self.side, height: Self.side)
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
                let location = WheelHitTesting.logical(point, side: Self.side)
                cursor = location
                hovered = WheelHitTesting.index(at: location, count: options.count, size: 300, hover: true).map { options[$0].id }
            } else { cursor = nil; hovered = nil }
        }
        .overlay {
            WheelFileTarget(options: options, hovered: $hovered, dragging: $dragging,
                            cursor: $cursor, drop: drop)
                .accessibilityHidden(true)
        }
    }
}
