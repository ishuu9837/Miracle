import AppKit

struct NotchGeometryProvider {
    let rect: CGRect
    let hardware: Bool
    init(frame: CGRect, inset: CGFloat, left: CGRect?, right: CGRect?) {
        if inset > 0, let left, let right, left.maxX < right.minX,
           left.maxX >= frame.minX, right.minX <= frame.maxX {
            hardware = true
            rect = CGRect(x: left.maxX, y: frame.maxY-inset, width: right.minX-left.maxX, height: inset)
        } else {
            hardware = false
            rect = CGRect(x: frame.midX-66, y: frame.maxY-27, width: 132, height: 23)
        }
    }
    @MainActor init(_ screen: NSScreen) {
        self.init(frame: screen.frame, inset: screen.safeAreaInsets.top,
                  left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea)
    }
    // The cutout is measured in screen points. Never scale it with the controls.
    func expandedFrame(content: CGSize, shadow: CGFloat) -> CGRect {
        let width = ceil(content.width) + 2 * shadow
        let height = ceil(content.height) + (hardware ? rect.height + shadow : 2 * shadow)
        let top = hardware ? rect.maxY : rect.minY + shadow - 4
        return CGRect(x: rect.midX - width/2, y: top - height, width: width, height: height)
    }
    func near(_ point: CGPoint) -> Bool { rect.insetBy(dx: -64, dy: -65).contains(point) }
}
