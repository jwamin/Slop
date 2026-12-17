import CoreGraphics

/// Crew-neck tee with long sleeves angled down to just above the hem. The sleeve print is a
/// tall strip (1050x4500) running down the length of the sleeve.
///
/// Geometry (unit box, aspect 1.25 so 1 unit of x = 1000 px and 1 unit of y = 1250 px):
/// - shoulder tip (0.19, 0.08), underarm (0.22, 0.30)
/// - cuff outer (0.02, 0.82), cuff inner (0.11, 0.84)
/// - sleeve axis runs from the midpoint of tip/underarm to the midpoint of the cuff.
/// `sleeveTiltDegrees` = atan(dx / dy) of that axis in box pixels (angle from vertical):
/// top mid (0.205, 0.19), cuff mid (0.065, 0.83): atan(0.14 / (0.64 * 1.25)) = 9.9 degrees.
/// The classic value 47 is for a short, steep sleeve and does not apply here.
/// LongSleeveStyleTests asserts the value against `axisTiltDegrees`.
enum LongSleeveStyle {
    static let shoulderTip = CGPoint(x: 0.19, y: 0.08)
    static let underarm = CGPoint(x: 0.22, y: 0.30)
    static let cuffOuter = CGPoint(x: 0.02, y: 0.82)
    static let cuffInner = CGPoint(x: 0.11, y: 0.84)
    static let aspectHeightOverWidth: CGFloat = 1.25

    /// Slope of the sleeve axis relative to vertical, in degrees, measured in box pixels
    /// (x scaled by 1, y by the box aspect): atan(dx / dy) where dx/dy go from the cuff
    /// midpoint up to the midpoint of shoulder tip and underarm.
    static var axisTiltDegrees: Double {
        let top = CGPoint(x: (shoulderTip.x + underarm.x) / 2, y: (shoulderTip.y + underarm.y) / 2)
        let cuff = CGPoint(x: (cuffOuter.x + cuffInner.x) / 2, y: (cuffOuter.y + cuffInner.y) / 2)
        let dx = Double(top.x - cuff.x)
        let dy = Double(cuff.y - top.y) * Double(aspectHeightOverWidth)
        return atan2(dx, dy) * 180 / .pi
    }

    static let spec = StyleSpec(
        aspectHeightOverWidth: aspectHeightOverWidth,
        bodyPrintSize: CGSize(width: 4500, height: 5400),
        sleevePrintSize: CGSize(width: 1050, height: 4500),
        bodyPlacement: Placement(x: 0.30, y: 0.16, width: 0.40),
        leftSleevePlacement: Placement(x: 0.04, y: 0.25, width: 0.09),
        // Strip 100 px wide x 429 px tall, centred on the sleeve axis near y = 0.58.
        viewerLeftSleeveFrame: Placement(x: 0.069, y: 0.41, width: 0.10),
        sleeveTiltDegrees: 9.9,
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97,
            sleeve: SideSleeve(topY: 0.08, bottomY: 0.88, topHalfWidth: 0.12, bottomHalfWidth: 0.10,
                               printPlacement: Placement(x: 0.42, y: 0.20, width: 0.16)),
            stripLeftX: 0.31, stripRightX: 0.60),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: shoulderTip,
            sleeve: .set(cuffOuter: cuffOuter, cuffInner: cuffInner),
            body: BodySpec(underarmY: underarm.y, underarmHalfWidth: 0.5 - underarm.x, hemY: 0.97, hemHalfWidth: 0.28)))
}
