import CoreGraphics

/// Placeholder geometry (boxy body, dropped shoulder, low underarm); tuned by its own task.
enum OversizedStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.1,
        bodyPrintSize: CGSize(width: 4500, height: 5400),
        sleevePrintSize: CGSize(width: 1350, height: 1350),
        bodyPlacement: Placement(x: 0.30, y: 0.19, width: 0.40),
        leftSleevePlacement: Placement(x: 0.02, y: 0.27, width: 0.11),
        viewerLeftSleeveFrame: Placement(x: 0.02, y: 0.27, width: 0.11),
        sleeveTiltDegrees: 70,
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97,
            sleeve: SideSleeve(topY: 0.07, bottomY: 0.33, topHalfWidth: 0.13, bottomHalfWidth: 0.10,
                               printPlacement: Placement(x: 0.415, y: 0.12, width: 0.17)),
            stripLeftX: 0.31, stripRightX: 0.60),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: CGPoint(x: 0.10, y: 0.13),
            shoulderBreak: CGPoint(x: 0.24, y: 0.06),
            sleeve: .set(cuffOuter: CGPoint(x: 0.01, y: 0.36), cuffInner: CGPoint(x: 0.10, y: 0.46)),
            body: BodySpec(underarmY: 0.40, underarmHalfWidth: 0.36, hemY: 0.97, hemHalfWidth: 0.36)))
}
