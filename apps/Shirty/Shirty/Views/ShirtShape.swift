import SwiftUI

/// T-shirt silhouette drawn in a unit box (use with `ShirtTemplate.aspectHeightOverWidth`).
struct ShirtShape: Shape {
    var style: ShirtStyle = .classic
    var side: ShirtSide = .front

    func path(in r: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height)
        }
        if side == .left || side == .right { return sideView(pt) }
        if style == .babydoll { return babydoll(pt) }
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

    /// Fitted, cropped body with cap sleeves and a scooped neckline.
    private func babydoll(_ pt: (CGFloat, CGFloat) -> CGPoint) -> Path {
        var p = Path()
        p.move(to: pt(0.38, 0.04))
        p.addLine(to: pt(0.25, 0.08))
        p.addLine(to: pt(0.08, 0.20))
        p.addLine(to: pt(0.13, 0.30))
        p.addLine(to: pt(0.25, 0.27))
        p.addQuadCurve(to: pt(0.24, 0.94), control: pt(0.31, 0.58))   // nipped waist, flared hem
        p.addLine(to: pt(0.76, 0.94))
        p.addQuadCurve(to: pt(0.75, 0.27), control: pt(0.69, 0.58))
        p.addLine(to: pt(0.87, 0.30))
        p.addLine(to: pt(0.92, 0.20))
        p.addLine(to: pt(0.75, 0.08))
        p.addLine(to: pt(0.62, 0.04))
        p.addQuadCurve(to: pt(0.38, 0.04), control: pt(0.5, 0.20))
        p.closeSubpath()
        return p
    }

    /// Side-on silhouette: narrow torso with the sleeve hanging in front of it.
    private func sideView(_ pt: (CGFloat, CGFloat) -> CGPoint) -> Path {
        let hem: CGFloat = style == .classic ? 0.97 : 0.94
        var p = Path()
        // Torso
        p.move(to: pt(0.40, 0.04))
        p.addLine(to: pt(0.60, 0.04))
        p.addLine(to: pt(0.69, 0.10))
        p.addLine(to: pt(0.69, hem))
        p.addLine(to: pt(0.31, hem))
        p.addLine(to: pt(0.31, 0.10))
        p.closeSubpath()
        // Sleeve (separate subpath, same winding, so the fill is a union)
        p.move(to: pt(0.37, 0.07))
        p.addLine(to: pt(0.63, 0.07))
        p.addLine(to: pt(0.60, 0.33))
        p.addLine(to: pt(0.40, 0.33))
        p.closeSubpath()
        return p
    }
}
