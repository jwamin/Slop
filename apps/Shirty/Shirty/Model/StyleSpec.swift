import CoreGraphics
import Foundation

/// A rectangle's top-left origin and width, normalised to the shirt box
/// (x and width to the box width, y to the box height). Height follows from the print aspect.
struct Placement: Equatable {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat

    /// The same placement on the other side of the shirt: x = 1 - x - width.
    var mirrored: Placement { Placement(x: 1 - x - width, y: y, width: width) }
}

enum Neckline: Equatable {
    case crew
    case scoop
    /// Straight lines to a point on the centre line at `depth` (normalised to box height).
    case v(depth: CGFloat)
}

/// How the arm is built into the outline. All points are for the viewer's left side,
/// in the unit box; the right side is mirrored.
enum SleeveKind: Equatable {
    /// Set-in sleeve (short, cap or long): outline runs shoulder tip, cuff outer, cuff inner,
    /// then back to the body underarm.
    case set(cuffOuter: CGPoint, cuffInner: CGPoint)
    /// No sleeve (tank): the armhole curves from the shoulder tip down to a point
    /// `armholeDepth` below the tip's y, on the body edge. `armholeDepth` wins:
    /// `BodySpec.underarmY` is ignored for this case (keep the two equal for clarity).
    case none(armholeDepth: CGFloat)
}

enum SeamKind: Equatable {
    /// Neck-to-underarm seam on each side.
    case raglan
}

struct BodySpec: Equatable {
    /// Underarm y and its distance from the centre line.
    var underarmY: CGFloat
    var underarmHalfWidth: CGFloat
    /// 0 = straight sides. Otherwise the side is a quad curve whose control point is this far
    /// inward of the underarm x, at `waistY` (a nipped waist).
    var waistInset: CGFloat = 0
    var waistY: CGFloat = 0
    var hemY: CGFloat
    var hemHalfWidth: CGFloat
}

/// Outline of the front/back silhouette, built by `SilhouetteBuilder`.
struct SilhouetteSpec: Equatable {
    var frontNeckline: Neckline
    /// nil = same as the front, except that a V front gives a crew back. An explicit value
    /// is always used as given.
    var backNeckline: Neckline? = nil
    /// y of the neckline's shoulder end, and its distance from the centre line.
    var neckY: CGFloat
    var neckHalfWidth: CGFloat
    /// Outer end of the shoulder (viewer's left).
    var shoulderTip: CGPoint
    /// Optional extra vertex on the shoulder line between neck and tip (dropped shoulder).
    var shoulderBreak: CGPoint? = nil
    var sleeve: SleeveKind
    var body: BodySpec
    var seams: [SeamKind] = []
}

/// Side-on (left/right) view numbers, normalised to the shirt box.
struct SideSleeve: Equatable {
    /// Trapezoid hanging in front of the torso.
    var topY: CGFloat
    var bottomY: CGFloat
    var topHalfWidth: CGFloat
    var bottomHalfWidth: CGFloat
    /// Where the sleeve print is shown face-on.
    var printPlacement: Placement
}

struct SideSpec: Equatable {
    var torsoLeftX: CGFloat
    var torsoRightX: CGFloat
    var neckY: CGFloat
    var neckHalfWidth: CGFloat
    var shoulderY: CGFloat
    var hemY: CGFloat
    /// nil: no sleeve shape or print in the side view (tank).
    var sleeve: SideSleeve?
    /// Left edge x of the wrap-around strips for the viewer-left and viewer-right body edges.
    var stripLeftX: CGFloat
    var stripRightX: CGFloat
    /// Width of the wrap-around strip, as a fraction of the shirt width.
    var stripWidth: CGFloat = 0.09
    /// Fraction of the body print (from its side edge) squeezed onto the strip.
    var stripFraction: CGFloat = 0.6
}

/// Everything that differs between garment styles. One file per style under `Styles/`.
struct StyleSpec: Equatable {
    var aspectHeightOverWidth: CGFloat
    var bodyPrintSize: CGSize
    var sleevePrintSize: CGSize
    /// Front/back print placement.
    var bodyPlacement: Placement
    /// Placement of the `.leftSleeve` area; the right sleeve is mirrored.
    var leftSleevePlacement: Placement
    /// Sleeve print frame on the viewer-left sleeve in front/back views; viewer-right is mirrored.
    var viewerLeftSleeveFrame: Placement
    /// Explicit degrees (clockwise on the viewer-left sleeve); the other side is negated.
    var sleeveTiltDegrees: Double
    var areas: [Area] = Area.allCases
    var side: SideSpec
    var showsInPicker: Bool = true
    var silhouette: SilhouetteSpec
}

extension ShirtStyle {
    var spec: StyleSpec {
        switch self {
        case .classic: ClassicStyle.spec
        case .babydoll: BabydollStyle.spec
        case .vneck: VNeckStyle.spec
        case .raglan: RaglanStyle.spec
        case .longSleeve: LongSleeveStyle.spec
        case .tank: TankStyle.spec
        case .oversized: OversizedStyle.spec
        }
    }
}
