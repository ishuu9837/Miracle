import SwiftUI

/// One sector of the XS wheel. Each straight edge is offset 1.3 points
/// from its radial divider, keeping the full seam parallel at every radius.
struct FilletedAnnularSector: Shape {
    let index: Int
    var count: Int = 8

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 300
        guard scale > 0, count > 0 else { return Path() }
        let origin = CGPoint(x: rect.midX, y: rect.midY)
        let half = CGFloat.pi / CGFloat(count)
        let axis = CGFloat(index) * 2 * half - .pi / 2
        let left = axis - half, right = axis + half
        var path = Path()
        func point(_ radius: CGFloat, _ angle: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + radius * scale * cos(angle),
                    y: origin.y + radius * scale * sin(angle))
        }
        // The fillet centre lies on a concentric circle and a parallel
        // offset line. Their intersection gives both tangency angles.
        let outer: CGFloat = 104, inner: CGFloat = 30.2
        let outside: CGFloat = 5.8, inside: CGFloat = 3.2
        let ro = outer - outside, ri = inner + inside
        let a = asin((1.3 + outside) / ro), b = asin((1.3 + inside) / ri)
        func arc(_ center: CGPoint, _ radius: CGFloat, _ start: CGFloat, _ end: CGFloat,
                 reversed: Bool = false) {
            path.addArc(center: center, radius: radius * scale, startAngle: .radians(start),
                        endAngle: .radians(end), clockwise: reversed)
        }
        arc(origin, outer, left + a, right - a)
        arc(point(ro, right - a), outside, right - a, right + .pi/2)
        arc(point(ri, right - b), inside, right + .pi/2, right - b + .pi)
        arc(origin, inner, right - b, axis, reversed: true)
        arc(origin, inner, axis, left + b, reversed: true)
        arc(point(ri, left + b), inside, left + b - .pi, left - .pi/2)
        arc(point(ro, left + a), outside, left - .pi/2, left + a)
        path.closeSubpath()
        return path
    }
}

struct MiracleHubStar: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width, rect.height) / 25.6
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + x * scale, y: rect.midY + y * scale)
        }
        var path = Path()
        path.move(to: p(0,-12.8))
        path.addQuadCurve(to: p(12.8,0), control: p(2.4,-2.4))
        path.addQuadCurve(to: p(0,12.8), control: p(2.4,2.4))
        path.addQuadCurve(to: p(-12.8,0), control: p(-2.4,2.4))
        path.addQuadCurve(to: p(0,-12.8), control: p(-2.4,-2.4))
        path.closeSubpath()
        return path
    }
}
