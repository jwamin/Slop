import CoreGraphics

/// Raglan tee: crew body, the shoulder line belongs to the sleeve, and seams run from the
/// neckline diagonally to the underarm. Seams only (two-tone is a later task).
enum RaglanStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.1,
        bodyPrintSize: CGSize(width: 4500, height: 5400),
        sleevePrintSize: CGSize(width: 1200, height: 1200),
        bodyPlacement: Placement(x: 0.30, y: 0.19, width: 0.40),
        leftSleevePlacement: Placement(x: 0.092, y: 0.198, width: 0.12),
        // Centred on the sleeve (below the seam), so the foreshortened, tilted print stays inside the outline.
        viewerLeftSleeveFrame: Placement(x: 0.092, y: 0.198, width: 0.12),
        // On-screen angles from vertical (box aspect 1.1 included): seam 30, sleeve top edge 50,
        // underside 45, sleeve axis about 47.
        sleeveTiltDegrees: 47,
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97,
            sleeve: SideSleeve(topY: 0.07, bottomY: 0.33, topHalfWidth: 0.13, bottomHalfWidth: 0.10,
                               printPlacement: Placement(x: 0.415, y: 0.12, width: 0.17)),
            stripLeftX: 0.31, stripRightX: 0.60),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .crew, neckY: 0.03, neckHalfWidth: 0.12,
            shoulderTip: CGPoint(x: 0.285, y: 0.065),
            sleeve: .set(cuffOuter: CGPoint(x: 0.03, y: 0.26), cuffInner: CGPoint(x: 0.12, y: 0.37)),
            body: BodySpec(underarmY: 0.28, underarmHalfWidth: 0.28, hemY: 0.97, hemHalfWidth: 0.28),
            seams: [.raglan]))
}
