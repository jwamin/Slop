import CoreGraphics

/// Crew-neck tee with long sleeves angled down to just above the hem. The sleeve print is a
/// tall strip (1050x4500) running down the length of the sleeve.
///
/// Geometry (unit box, aspect 1.25 so 1 unit of x = 1000 px and 1 unit of y = 1250 px):
/// - shoulder tip (0.19, 0.08), underarm (0.22, 0.30)
/// - cuff outer (0.02, 0.82), cuff inner (0.09, 0.835): the sleeve narrows from about 80 px at
///   the underarm to about 70 px at the cuff.
/// - the sleeve axis runs from the midpoint of tip/underarm (0.205, 0.19) to the cuff midpoint
///   (0.055, 0.8275).
/// `sleeveTiltDegrees` = atan(dx / dy) of that axis in box pixels (angle from vertical):
/// atan(0.15 / (0.6375 * 1.25)) = 10.7 degrees. The classic value 47 is for a short, steep
/// sleeve and does not apply here. LongSleeveStyleTests re-derives the angle independently.
enum LongSleeveStyle {
    static let shoulderTip = CGPoint(x: 0.19, y: 0.08)
    static let underarm = CGPoint(x: 0.22, y: 0.30)
    static let cuffOuter = CGPoint(x: 0.02, y: 0.82)
    static let cuffInner = CGPoint(x: 0.09, y: 0.835)
    static let aspectHeightOverWidth: CGFloat = 1.25

    static let spec = StyleSpec(
        aspectHeightOverWidth: aspectHeightOverWidth,
        bodyPrintSize: CGSize(width: 4500, height: 5400),
        sleevePrintSize: CGSize(width: 1050, height: 4500),
        bodyPlacement: Placement(x: 0.30, y: 0.16, width: 0.40),
        leftSleevePlacement: Placement(x: 0.04, y: 0.25, width: 0.09),
        // Strip 75 px wide x 321 px tall (58 px wide once foreshortened), centred on the sleeve
        // axis at y = 0.58.
        viewerLeftSleeveFrame: Placement(x: 0.076, y: 0.452, width: 0.075),
        sleeveTiltDegrees: 10.7,
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97,
            sleeve: SideSleeve(topY: 0.08, bottomY: 0.88, topHalfWidth: 0.10, bottomHalfWidth: 0.09,
                               printPlacement: Placement(x: 0.42, y: 0.20, width: 0.16)),
            stripLeftX: 0.31, stripRightX: 0.60),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: shoulderTip,
            sleeve: .set(cuffOuter: cuffOuter, cuffInner: cuffInner),
            body: BodySpec(underarmY: underarm.y, underarmHalfWidth: 0.5 - underarm.x, hemY: 0.97, hemHalfWidth: 0.28)))
}
