import CoreGraphics

/// Sleeveless tank top: narrow straps, wide armholes, scooped front neck and a shallower
/// (crew) back neck. Only front and back can be printed; the sleeve numbers below are
/// required by the spec but never rendered.
enum TankStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.1,
        bodyPrintSize: CGSize(width: 3600, height: 4800),
        sleevePrintSize: CGSize(width: 1200, height: 1200),   // unused: sleeves are unavailable
        // Sits below the scoop and between the armholes.
        bodyPlacement: Placement(x: 0.32, y: 0.20, width: 0.36),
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
            frontNeckline: .scoop, backNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.13,
            shoulderTip: CGPoint(x: 0.27, y: 0.05),
            sleeve: .none(armholeDepth: 0.24),
            body: BodySpec(underarmY: 0.29, underarmHalfWidth: 0.23, hemY: 0.97, hemHalfWidth: 0.25)))
}
