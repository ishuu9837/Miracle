import SwiftUI

/// One coordinate-based hit test is shared by hover and drop. Each sector's
/// SwiftUI layout fills the same square, so separate drop modifiers overlap.
enum WheelHitTesting {
    static let size: CGFloat = 340
    static func index(at point: CGPoint, count: Int, size: CGFloat = 340, hub: CGFloat? = nil) -> Int? {
        guard count > 0, count <= 10 else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: size, height: size)
        let dx = point.x-size/2, dy = point.y-size/2
        let r = hypot(dx,dy)
        guard r >= (hub ?? (size/2-8)*0.37), r <= size/2-8 else { return nil }
        let turn = (atan2(dy,dx) + .pi/2) / (2 * .pi)
        let index = (Int((turn * Double(count)).rounded()) + count) % count
        // Bridge the decorative seams only across the straight sides. Rounded
        // corners at the inner and outer rims remain outside the drop target.
        let inner = hub ?? (size/2-8)*0.37
        let corner = min(12,inner*0.24)
        if count > 1, r >= inner + corner, r <= size/2-8-corner { return index }
        return WheelSector(index: index, count: count, hub: hub).path(in: bounds).contains(point) ? index : nil
    }
}

// NSDraggingInfo is needed to control the Finder drag image. A single
// destination owns the wheel so changing sectors never restarts the drag.
struct WheelFileTarget: NSViewRepresentable {
    let options: [FileOption]
    @Binding var hovered: String?
    @Binding var dragging: Bool
    let size: CGFloat
    let hub: CGFloat
    let drop: ([NSItemProvider], FileOption) -> Void

    func makeNSView(context: Context) -> Destination {
        let view = Destination()
        view.registerForDraggedTypes([.fileURL])
        return view
    }

    func updateNSView(_ view: Destination, context: Context) { view.target = self }

    final class Destination: NSView {
        var target: WheelFileTarget?
        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            // Ordinary clicks belong to the SwiftUI buttons below this view.
            if NSApp.currentEvent?.type == .leftMouseDown { return nil }
            return super.hitTest(point)
        }

        private func hidePreview(_ sender: NSDraggingInfo) {
            sender.enumerateDraggingItems(options: [], for: self, classes: [NSURL.self],
                                         searchOptions: [.urlReadingFileURLsOnly: true]) { item, _, _ in
                item.setDraggingFrame(item.draggingFrame, contents: nil)
            }
        }

        override func updateDraggingItemsForDrag(_ sender: NSDraggingInfo?) {
            if let sender { hidePreview(sender) }
        }

        private func option(_ sender: NSDraggingInfo) -> FileOption? {
            guard let target, bounds.width > 0, bounds.height > 0 else { return nil }
            let local = convert(sender.draggingLocation, from: nil)
            let p = CGPoint(x: local.x * target.size / bounds.width, y: local.y * target.size / bounds.height)
            guard let i = WheelHitTesting.index(at: p, count: target.options.count, size: target.size,
                                                hub: target.hub) else { return nil }
            return target.options[i]
        }

        override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
            target?.dragging = true
            hidePreview(sender)
            return draggingUpdated(sender)
        }

        override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
            let id = option(sender)?.id
            if target?.hovered != id { target?.hovered = id }
            return id == nil ? [] : .copy
        }

        override func draggingExited(_ sender: NSDraggingInfo?) {
            target?.dragging = false
            target?.hovered = nil
        }

        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
            defer { target?.dragging = false }
            // Resolve again at release, even if the mode changed mid-drag.
            guard let target, let choice = option(sender),
                  let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                     options: [.urlReadingFileURLsOnly: true]) as? [NSURL], !urls.isEmpty else { return false }
            target.drop(urls.map { NSItemProvider(object: $0) }, choice)
            return true
        }
    }
}
