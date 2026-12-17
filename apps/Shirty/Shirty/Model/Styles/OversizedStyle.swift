import CoreGraphics

/// Boxy, dropped-shoulder tee. All numbers are in the unit box; the front/back box is
/// 1000 x 1100 when quoted in pixels below.
///
/// Silhouette (viewer's left, px): neck (380,33), shoulder seam "break" (180,88) at the body edge's
/// shoulder line, sleeve top "tip" (90,154) down the arm, wide short sleeve to the cuff
/// outer (10,385) / inner (90,517), low underarm (160,429). The body is 0.68 of the box wide
/// (classic: 0.56), so the shoulder seam sits at x=180 against a body edge at x=160, and the
/// sleeve opening (tip to underarm) is about 285 px tall.
enum OversizedStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.1,
        bodyPrintSize: CGSize(width: 4500, height: 5400),
        sleevePrintSize: CGSize(width: 1350, height: 1350),
        // 0.42 wide x 0.504 high (px 420 x 504) at y 0.18: top clears the crew neck's lowest
        // point (y = neckY + crewDepth / 2 = 0.09) by about 0.09; the print stays 0.13 clear of
        // each body side (edge at x = 0.16 / 0.84).
        bodyPlacement: Placement(x: 0.29, y: 0.18, width: 0.42),
        // Editor placement of the sleeve area; same frame as the mockup's sleeve print.
        // Frame centre (88,352) px sits about 55% down the sleeve axis, nudged toward the shoulder.
        leftSleevePlacement: Placement(x: 0.028, y: 0.266, width: 0.12),
        viewerLeftSleeveFrame: Placement(x: 0.028, y: 0.266, width: 0.12),
        // Sleeve axis (px in the 1000 x 1100 box; "up" of the print follows it toward the
        // shoulder): shoulder end centre = midpoint(tip (90,154), underarm (160,429))
        // = (125,291.5); cuff centre = midpoint(cuffOuter (10,385), cuffInner (90,517))
        // = (50,451). dx = 75, dy = 159.5 (the 1.1 box aspect is already in dy), so the
        // clockwise rotation on the viewer-left sleeve is atan(75 / 159.5) = 25.2 degrees.
        sleeveTiltDegrees: 25,
        side: SideSpec(
            // Boxy torso 0.27...0.73 (classic 0.31...0.69). Wrap strips are 0.09 wide on each
            // torso edge: 0.27...0.36 and 0.64...0.73. The sleeve trapezoid (half widths
            // 0.135 top, 0.12 bottom) spans 0.365...0.635 at most, clear of both.
            torsoLeftX: 0.27, torsoRightX: 0.73, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97,
            sleeve: SideSleeve(topY: 0.07, bottomY: 0.38, topHalfWidth: 0.135, bottomHalfWidth: 0.12,
                               printPlacement: Placement(x: 0.405, y: 0.13, width: 0.19)),
            stripLeftX: 0.27, stripRightX: 0.64),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: CGPoint(x: 0.09, y: 0.14),
            shoulderBreak: CGPoint(x: 0.18, y: 0.08),
            sleeve: .set(cuffOuter: CGPoint(x: 0.01, y: 0.35), cuffInner: CGPoint(x: 0.09, y: 0.47)),
            body: BodySpec(underarmY: 0.39, underarmHalfWidth: 0.34, hemY: 0.97, hemHalfWidth: 0.34)))
}
