import SwiftUI

/// One coordinate-based hit test is shared by hover and drop. Each sector's
/// SwiftUI layout fills the same square, so separate drop modifiers overlap.
enum WheelHitTesting {
    static func logical(_ point: CGPoint, side: CGFloat) -> CGPoint {
        CGPoint(x: point.x + (300-side)/2, y: point.y + (300-side)/2)
    }

    static func index(at point: CGPoint, count: Int, size: CGFloat = 340, hub: CGFloat? = nil, hover: Bool = false) -> Int? {
        guard count > 0, count <= 10 else { return nil }
        let dx = point.x-size/2, dy = point.y-size/2
        let radius = hypot(dx,dy)
        guard radius >= (hub ?? 30.2 * size/300), radius <= 104 * size/300 else { return nil }
        let turn = (atan2(dy,dx) + .pi/2) / (2 * .pi)
        let index = (Int((turn * Double(count)).rounded()) + count) % count
        // Keep highlights stable across the decorative gap, but require an
        // actual sector hit on release, including at the rounded corners.
        if hover && count > 1 && radius >= 34 * size/300 && radius <= 98 * size/300 { return index }
        let bounds = CGRect(x: 0,y: 0,width: size,height: size)
        return FilletedAnnularSector(index: index, count: count).path(in: bounds).contains(point) ? index : nil
    }
}

// NSDraggingInfo is needed to control the Finder drag image. A single
// destination owns the wheel so changing sectors never restarts the drag.
struct WheelFileTarget: NSViewRepresentable {
    let options: [FileOption]
    @Binding var hovered: String?
    @Binding var dragging: Bool
    @Binding var cursor: CGPoint?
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

        private func option(_ sender: NSDraggingInfo, hover: Bool = false) -> FileOption? {
            guard let target, bounds.width > 0, bounds.height > 0 else { return nil }
            let local = convert(sender.draggingLocation, from: nil)
            let p = WheelHitTesting.logical(local, side: bounds.width)
            if target.cursor != p { target.cursor = p }
            guard let i = WheelHitTesting.index(at: p, count: target.options.count, size: 300, hover: hover) else { return nil }
            return target.options[i]
        }

        override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
            target?.dragging = true
            hidePreview(sender)
            return draggingUpdated(sender)
        }

        override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
            let id = option(sender, hover: true)?.id
            if target?.hovered != id { target?.hovered = id }
            return id == nil ? [] : .copy
        }

        override func draggingExited(_ sender: NSDraggingInfo?) {
            target?.dragging = false
            target?.cursor = nil
            target?.hovered = nil
        }

        override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
            defer { target?.dragging = false; target?.cursor = nil }
            // Resolve again at release, even if the mode changed mid-drag.
            guard let target, let choice = option(sender),
                  let urls = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self],
                     options: [.urlReadingFileURLsOnly: true]) as? [NSURL], !urls.isEmpty else { return false }
            target.drop(urls.map { NSItemProvider(object: $0) }, choice)
            return true
        }
    }
}
