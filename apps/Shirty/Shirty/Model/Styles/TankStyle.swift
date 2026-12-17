import CoreGraphics

/// Placeholder geometry (straps, no sleeves); tuned by its own task.
enum TankStyle {
    static let spec = StyleSpec(
        aspectHeightOverWidth: 1.1,
        bodyPrintSize: CGSize(width: 3600, height: 4800),
        sleevePrintSize: CGSize(width: 1200, height: 1200),   // unused: sleeves are unavailable
        bodyPlacement: Placement(x: 0.31, y: 0.20, width: 0.38),
        leftSleevePlacement: Placement(x: 0.05, y: 0.15, width: 0.12),
        viewerLeftSleeveFrame: Placement(x: 0.09, y: 0.175, width: 0.12),
        sleeveTiltDegrees: 47,
        areas: [.front, .back],
        side: SideSpec(
            torsoLeftX: 0.31, torsoRightX: 0.69, neckY: 0.04, neckHalfWidth: 0.10,
            shoulderY: 0.10, hemY: 0.97, sleeve: nil,
            stripLeftX: 0.31, stripRightX: 0.60),
        showsInPicker: false,
        silhouette: SilhouetteSpec(
            frontNeckline: .scoop, neckY: 0.03, neckHalfWidth: 0.10,
            shoulderTip: CGPoint(x: 0.33, y: 0.04),
            sleeve: .none(armholeDepth: 0.24),
            body: BodySpec(underarmY: 0.28, underarmHalfWidth: 0.22, hemY: 0.97, hemHalfWidth: 0.22)))
}
