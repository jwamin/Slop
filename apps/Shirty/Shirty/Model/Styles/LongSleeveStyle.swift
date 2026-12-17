import CoreGraphics

/// Placeholder geometry (long set-in sleeves, tall strip sleeve print); tuned by its own task.
enum LongSleeveStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.25,
        bodyPrintSize: CGSize(width: 4500, height: 5400),
        sleevePrintSize: CGSize(width: 1050, height: 4500),
        bodyPlacement: Placement(x: 0.30, y: 0.15, width: 0.40),
        leftSleevePlacement: Placement(x: 0.05, y: 0.25, width: 0.07),
        viewerLeftSleeveFrame: Placement(x: 0.15, y: 0.22, width: 0.06),
        sleeveTiltDegrees: 12,
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97,
            sleeve: SideSleeve(topY: 0.07, bottomY: 0.33, topHalfWidth: 0.13, bottomHalfWidth: 0.10,
                               printPlacement: Placement(x: 0.415, y: 0.12, width: 0.17)),
            stripLeftX: 0.31, stripRightX: 0.60),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: CGPoint(x: 0.22, y: 0.07),
            sleeve: .set(cuffOuter: CGPoint(x: 0.02, y: 0.80), cuffInner: CGPoint(x: 0.14, y: 0.80)),
            body: BodySpec(underarmY: 0.30, underarmHalfWidth: 0.28, hemY: 0.97, hemHalfWidth: 0.28)))
}
