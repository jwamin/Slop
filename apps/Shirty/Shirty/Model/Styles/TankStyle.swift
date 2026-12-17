import CoreGraphics

/// Sleeveless tank top: narrow straps, wide armholes, scooped front neck and a shallower
/// (crew) back neck. Only front and back can be printed; the sleeve numbers below are
/// required by the spec but never rendered.
///
/// Numbers (unit box, viewer's left; the builder bows the armhole +0.05 inward of the
/// tip/underarm midpoint, control point (0.335, 0.218)):
/// - neck edge x = 0.5 - 0.12 = 0.38, shoulder tip x = 0.31: strap 0.07 wide (body is 0.48 wide).
/// - underarm x = 0.5 - 0.24 = 0.26, so the tip sits 0.05 inside it.
/// - armhole x(t) = 0.31(1-t)^2 + 2t(1-t)(0.335) + 0.26t^2 peaks near 0.3165 at y about 0.21,
///   a cut of about 0.056 of the width into the body.
/// - scoop low point y = 0.03 + 0.16 / 2 = 0.11; back crew low point 0.09.
/// - print: x 0.335 to 0.665, y 0.20 to 0.60 (0.33 wide, 0.33 * 4/3 / 1.1 = 0.40 tall):
///   0.0185 clear of the armhole peak, 0.09 below the scoop.
enum TankStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.1,
        bodyPrintSize: CGSize(width: 3600, height: 4800),
        sleevePrintSize: CGSize(width: 1200, height: 1200),   // unused: sleeves are unavailable
        // Sits below the scoop and between the armholes.
        bodyPlacement: Placement(x: 0.335, y: 0.20, width: 0.33),
        leftSleevePlacement: Placement(x: 0.05, y: 0.15, width: 0.12),
        viewerLeftSleeveFrame: Placement(x: 0.09, y: 0.175, width: 0.12),
        sleeveTiltDegrees: 47,
        areas: [.front, .back],
        side: SideSpec(
            torsoLeftX: 0.34, torsoRightX: 0.66, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97, sleeve: nil,
            stripLeftX: 0.34, stripRightX: 0.57),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .scoop, backNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: CGPoint(x: 0.31, y: 0.05),
            sleeve: .none(armholeDepth: 0.24),
            body: BodySpec(underarmY: 0.29, underarmHalfWidth: 0.24, hemY: 0.97, hemHalfWidth: 0.25)))
}
