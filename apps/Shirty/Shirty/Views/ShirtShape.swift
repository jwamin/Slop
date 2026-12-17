import SwiftUI

/// T-shirt silhouette drawn in a unit box (use with `ShirtTemplate.aspectHeightOverWidth`).
/// A thin wrapper: the outline comes from the style's `StyleSpec` via `SilhouetteBuilder`.
struct ShirtShape: Shape {
    var style: ShirtStyle = .classic
    var side: ShirtSide = .front

    func path(in r: CGRect) -> Path {
        let spec = style.spec
        switch side {
        case .front: return SilhouetteBuilder.frontBackPath(spec.silhouette, isBack: false, in: r)
        case .back: return SilhouetteBuilder.frontBackPath(spec.silhouette, isBack: true, in: r)
        case .left, .right: return SilhouetteBuilder.sidePath(spec.side, in: r)
        }
    }
}

/// Seam lines (e.g. raglan) stroked over the fill, kept apart from `ShirtShape`
/// so the fill and the clip mask stay one outline. Empty for styles without seams.
struct ShirtSeamsShape: Shape {
    var style: ShirtStyle = .classic
    var side: ShirtSide = .front

    func path(in r: CGRect) -> Path {
        guard side == .front || side == .back else { return Path() }
        return SilhouetteBuilder.seamsPath(style.spec.silhouette, in: r)
    }
}

/// The single path builder for all styles.
enum SilhouetteBuilder {
    /// Control-point depth below the neck line for crew and scoop necks.
    static let crewDepth: CGFloat = 0.12
    static let scoopDepth: CGFloat = 0.16

    private struct Frame {
        let r: CGRect
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height)
        }
        func pt(_ p: CGPoint) -> CGPoint { pt(p.x, p.y) }
        func mirror(_ p: CGPoint) -> CGPoint { pt(1 - p.x, p.y) }
    }

    static func frontBackPath(_ s: SilhouetteSpec, isBack: Bool, in r: CGRect) -> Path {
        let f = Frame(r: r)
        var neckline = s.frontNeckline
        if isBack {
            if let explicit = s.backNeckline {
                neckline = explicit
            } else if case .v = neckline {
                neckline = .crew
            }
        }

        let neckL = CGPoint(x: 0.5 - s.neckHalfWidth, y: s.neckY)
        let neckR = CGPoint(x: 0.5 + s.neckHalfWidth, y: s.neckY)
        let b = s.body
        let underarm = CGPoint(x: 0.5 - b.underarmHalfWidth, y: b.underarmY)
        let hemL = CGPoint(x: 0.5 - b.hemHalfWidth, y: b.hemY)
        let hemR = CGPoint(x: 0.5 + b.hemHalfWidth, y: b.hemY)

        var p = Path()
        // Left shoulder and sleeve, neck to underarm (viewer's left).
        p.move(to: f.pt(neckL))
        if let brk = s.shoulderBreak { p.addLine(to: f.pt(brk)) }
        p.addLine(to: f.pt(s.shoulderTip))
        var armUnderarm = underarm
        switch s.sleeve {
        case let .set(cuffOuter, cuffInner):
            p.addLine(to: f.pt(cuffOuter))
            p.addLine(to: f.pt(cuffInner))
            p.addLine(to: f.pt(underarm))
        case let .none(depth):
            armUnderarm = CGPoint(x: underarm.x, y: s.shoulderTip.y + depth)
            p.addQuadCurve(to: f.pt(armUnderarm), control: f.pt(armholeControl(tip: s.shoulderTip, underarm: armUnderarm)))
        }
        // Left side down to the hem.
        if b.waistInset == 0 {
            p.addLine(to: f.pt(hemL))
        } else {
            p.addQuadCurve(to: f.pt(hemL), control: f.pt(armUnderarm.x + b.waistInset, b.waistY))
        }
        p.addLine(to: f.pt(hemR))
        // Right side up to the underarm.
        let armUnderarmR = CGPoint(x: 1 - armUnderarm.x, y: armUnderarm.y)
        if b.waistInset == 0 {
            p.addLine(to: f.pt(armUnderarmR))
        } else {
            p.addQuadCurve(to: f.pt(armUnderarmR), control: f.pt(1 - (armUnderarm.x + b.waistInset), b.waistY))
        }
        // Right sleeve and shoulder, underarm to neck.
        switch s.sleeve {
        case let .set(cuffOuter, cuffInner):
            p.addLine(to: f.mirror(cuffInner))
            p.addLine(to: f.mirror(cuffOuter))
        case .none:
            p.addQuadCurve(to: f.mirror(s.shoulderTip),
                           control: f.mirror(armholeControl(tip: s.shoulderTip, underarm: armUnderarm)))
        }
        if case .set = s.sleeve { p.addLine(to: f.mirror(s.shoulderTip)) }
        if let brk = s.shoulderBreak { p.addLine(to: f.mirror(brk)) }
        p.addLine(to: f.pt(neckR))
        // Neckline back to the start.
        switch neckline {
        case .crew:
            p.addQuadCurve(to: f.pt(neckL), control: f.pt(0.5, s.neckY + crewDepth))
        case .scoop:
            p.addQuadCurve(to: f.pt(neckL), control: f.pt(0.5, s.neckY + scoopDepth))
        case let .v(depth):
            p.addLine(to: f.pt(0.5, depth))
            p.addLine(to: f.pt(neckL))
        }
        p.closeSubpath()
        return p
    }

    /// The armhole of a sleeveless style bows inward.
    private static func armholeControl(tip: CGPoint, underarm: CGPoint) -> CGPoint {
        CGPoint(x: (tip.x + underarm.x) / 2 + 0.05, y: tip.y + (underarm.y - tip.y) * 0.7)
    }

    /// Seam lines, neck edge to underarm on both sides.
    static func seamsPath(_ s: SilhouetteSpec, in r: CGRect) -> Path {
        let f = Frame(r: r)
        var p = Path()
        guard s.seams.contains(.raglan) else { return p }
        let neckL = CGPoint(x: 0.5 - s.neckHalfWidth, y: s.neckY)
        let underarm = CGPoint(x: 0.5 - s.body.underarmHalfWidth, y: s.body.underarmY)
        p.move(to: f.pt(neckL))
        p.addLine(to: f.pt(underarm))
        p.move(to: f.mirror(neckL))
        p.addLine(to: f.mirror(underarm))
        return p
    }

    /// Side-on silhouette: narrow torso with the sleeve (if any) hanging in front of it.
    static func sidePath(_ s: SideSpec, in r: CGRect) -> Path {
        let f = Frame(r: r)
        var p = Path()
        // Torso
        p.move(to: f.pt(0.5 - s.neckHalfWidth, s.neckY))
        p.addLine(to: f.pt(0.5 + s.neckHalfWidth, s.neckY))
        p.addLine(to: f.pt(s.torsoRightX, s.shoulderY))
        p.addLine(to: f.pt(s.torsoRightX, s.hemY))
        p.addLine(to: f.pt(s.torsoLeftX, s.hemY))
        p.addLine(to: f.pt(s.torsoLeftX, s.shoulderY))
        p.closeSubpath()
        // Sleeve (separate subpath, same winding, so the fill is a union)
        if let sl = s.sleeve {
            p.move(to: f.pt(0.5 - sl.topHalfWidth, sl.topY))
            p.addLine(to: f.pt(0.5 + sl.topHalfWidth, sl.topY))
            p.addLine(to: f.pt(0.5 + sl.bottomHalfWidth, sl.bottomY))
            p.addLine(to: f.pt(0.5 - sl.bottomHalfWidth, sl.bottomY))
            p.closeSubpath()
        }
        return p
    }
}
