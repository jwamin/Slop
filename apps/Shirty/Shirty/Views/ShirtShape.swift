import SwiftUI

/// T-shirt silhouette drawn in a unit box (use with `ShirtTemplate.aspectHeightOverWidth`).
struct ShirtShape: Shape {
    func path(in r: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height)
        }
        var p = Path()
        p.move(to: pt(0.38, 0.03))
        p.addLine(to: pt(0.22, 0.07))
        p.addLine(to: pt(0.02, 0.24))
        p.addLine(to: pt(0.11, 0.35))
        p.addLine(to: pt(0.22, 0.28))
        p.addLine(to: pt(0.22, 0.97))
        p.addLine(to: pt(0.78, 0.97))
        p.addLine(to: pt(0.78, 0.28))
        p.addLine(to: pt(0.89, 0.35))
        p.addLine(to: pt(0.98, 0.24))
        p.addLine(to: pt(0.78, 0.07))
        p.addLine(to: pt(0.62, 0.03))
        p.addQuadCurve(to: pt(0.38, 0.03), control: pt(0.5, 0.15))
        p.closeSubpath()
        return p
    }
}
