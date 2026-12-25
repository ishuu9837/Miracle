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
        return WheelSector(index: index, count: count, hub: hub).path(in: bounds).contains(point) ? index : nil
    }
}

@MainActor struct WheelDropDelegate: DropDelegate {
    let options: [FileOption]
    @Binding var hovered: String?
    let size: CGFloat
    let hub: CGFloat
    let drop: ([NSItemProvider], FileOption) -> Void
    func validateDrop(info: DropInfo) -> Bool { info.hasItemsConforming(to: [.fileURL]) }
    func dropEntered(info: DropInfo) { update(info.location) }
    func dropExited(info: DropInfo) { hovered = nil }
    func dropUpdated(info: DropInfo) -> DropProposal? {
        update(info.location)
        return DropProposal(operation: hovered == nil ? .forbidden : .copy)
    }
    func performDrop(info: DropInfo) -> Bool {
        // Never use the hover label to decide the operation: it may be stale
        // after a mode switch or after macOS sends overlapping hover callbacks.
        guard let index = WheelHitTesting.index(at: info.location, count: options.count, size: size, hub: hub) else { return false }
        let option = options[index]
        hovered = option.id
        drop(info.itemProviders(for: [.fileURL]),option)
        return true
    }
    private func update(_ point: CGPoint) {
        hovered = WheelHitTesting.index(at: point, count: options.count, size: size, hub: hub).map { options[$0].id }
    }
}
