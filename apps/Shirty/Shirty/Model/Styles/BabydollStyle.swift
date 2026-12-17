import CoreGraphics

/// Fitted, cropped body with cap sleeves and a scooped neckline.
enum BabydollStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.0,
        bodyPrintSize: CGSize(width: 3600, height: 4200),
        sleevePrintSize: CGSize(width: 900, height: 900),
        bodyPlacement: Placement(x: 0.31, y: 0.18, width: 0.38),
        leftSleevePlacement: Placement(x: 0.08, y: 0.14, width: 0.10),
        viewerLeftSleeveFrame: Placement(x: 0.13, y: 0.155, width: 0.10),
        sleeveTiltDegrees: 55,
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.94,
            sleeve: SideSleeve(topY: 0.07, bottomY: 0.33, topHalfWidth: 0.13, bottomHalfWidth: 0.10,
                               printPlacement: Placement(x: 0.415, y: 0.12, width: 0.17)),
            stripLeftX: 0.31, stripRightX: 0.60),
        silhouette: SilhouetteSpec(
            frontNeckline: .scoop, neckY: 0.04, neckHalfWidth: 0.12,
            shoulderTip: CGPoint(x: 0.25, y: 0.08),
            sleeve: .set(cuffOuter: CGPoint(x: 0.08, y: 0.20), cuffInner: CGPoint(x: 0.13, y: 0.30)),
            body: BodySpec(underarmY: 0.27, underarmHalfWidth: 0.25,
                           waistInset: 0.06, waistY: 0.58, hemY: 0.94, hemHalfWidth: 0.26)))
}
