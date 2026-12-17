import CoreGraphics

/// Classic tee body with a V front neckline and a crew back (the builder gives a V front a crew
/// back when `backNeckline` is nil). The body print is lowered so its top edge clears the V tip;
/// the spec has one body placement, so the back print sits at the same height.
enum VNeckStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.1,
        bodyPrintSize: CGSize(width: 4500, height: 5400),
        sleevePrintSize: CGSize(width: 1200, height: 1200),
        bodyPlacement: Placement(x: 0.30, y: 0.25, width: 0.40),
        leftSleevePlacement: Placement(x: 0.05, y: 0.15, width: 0.12),
        viewerLeftSleeveFrame: Placement(x: 0.09, y: 0.175, width: 0.12),
        sleeveTiltDegrees: 47,
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97,
            sleeve: SideSleeve(topY: 0.07, bottomY: 0.33, topHalfWidth: 0.13, bottomHalfWidth: 0.10,
                               printPlacement: Placement(x: 0.415, y: 0.12, width: 0.17)),
            stripLeftX: 0.31, stripRightX: 0.60),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .v(depth: 0.20), neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: CGPoint(x: 0.22, y: 0.07),
            sleeve: .set(cuffOuter: CGPoint(x: 0.02, y: 0.24), cuffInner: CGPoint(x: 0.11, y: 0.35)),
            body: BodySpec(underarmY: 0.28, underarmHalfWidth: 0.28, hemY: 0.97, hemHalfWidth: 0.28)))
}
