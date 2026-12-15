import CoreGraphics
import Foundation

/// Camera position for mockup previews. Left/right are the wearer's left/right.
enum ShirtSide: String, CaseIterable, Identifiable {
    case front, back, left, right

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    /// The body print area this view shows (side views show none face-on).
    var bodyArea: Area? {
        switch self {
        case .front: .front
        case .back: .back
        case .left, .right: nil
        }
    }
}

/// Where a sleeve sits on screen, from the viewer's point of view.
enum SleeveSlot { case viewerLeft, viewerRight }

/// Geometry of the shirt and its print areas, per style. Single source of truth for
/// the editor, mockup, export, and (later) mapping area textures onto a 3D model.
enum ShirtTemplate {
    /// Height / width of the shirt silhouette box.
    static func aspectHeightOverWidth(for style: ShirtStyle) -> CGFloat {
        switch style {
        case .classic: 1.1
        case .babydoll: 1.0   // cropped, shorter body
        }
    }

    /// Print resolution in pixels.
    static func printSize(for area: Area, style: ShirtStyle = .classic) -> CGSize {
        switch (style, area) {
        case (.classic, .front), (.classic, .back): CGSize(width: 4500, height: 5400)
        case (.classic, _): CGSize(width: 1200, height: 1200)
        case (.babydoll, .front), (.babydoll, .back): CGSize(width: 3600, height: 4200)
        case (.babydoll, _): CGSize(width: 900, height: 900)   // cap sleeves
        }
    }

    /// Width / height of an area's print canvas.
    static func aspect(for area: Area, style: ShirtStyle = .classic) -> CGFloat {
        let s = printSize(for: area, style: style)
        return s.width / s.height
    }

    /// Top-left origin (normalised to shirt width/height) and width (fraction of shirt width).
    /// Height follows from the print aspect ratio.
    private static func placement(for area: Area, style: ShirtStyle) -> (x: CGFloat, y: CGFloat, width: CGFloat) {
        switch (style, area) {
        case (.classic, .front), (.classic, .back): (0.30, 0.17, 0.40)
        case (.classic, .leftSleeve): (0.05, 0.15, 0.12)
        case (.classic, .rightSleeve): (0.83, 0.15, 0.12)
        case (.babydoll, .front), (.babydoll, .back): (0.31, 0.18, 0.38)
        case (.babydoll, .leftSleeve): (0.08, 0.14, 0.10)
        case (.babydoll, .rightSleeve): (0.82, 0.14, 0.10)
        }
    }

    /// Frame of an area inside a shirt box of the given size.
    static func frame(for area: Area, in size: CGSize, style: ShirtStyle = .classic) -> CGRect {
        let p = placement(for: area, style: style)
        let w = size.width * p.width
        return CGRect(x: size.width * p.x, y: size.height * p.y, width: w, height: w / aspect(for: area, style: style))
    }

    // MARK: Sleeve placement for front/back views

    /// Front view: the wearer's left sleeve is on the viewer's right; the back view mirrors that.
    static func slot(for area: Area, side: ShirtSide) -> SleeveSlot? {
        switch (area, side) {
        case (.leftSleeve, .front), (.rightSleeve, .back): .viewerRight
        case (.rightSleeve, .front), (.leftSleeve, .back): .viewerLeft
        default: nil
        }
    }

    static func sleeveFrame(for area: Area, slot: SleeveSlot, in size: CGSize, style: ShirtStyle) -> CGRect {
        let x: CGFloat, y: CGFloat, w: CGFloat
        switch (style, slot) {
        case (.classic, .viewerLeft): (x, y, w) = (0.09, 0.175, 0.12)
        case (.classic, .viewerRight): (x, y, w) = (0.79, 0.175, 0.12)
        case (.babydoll, .viewerLeft): (x, y, w) = (0.13, 0.155, 0.10)
        case (.babydoll, .viewerRight): (x, y, w) = (0.77, 0.155, 0.10)
        }
        let width = size.width * w
        return CGRect(x: size.width * x, y: size.height * y, width: width,
                      height: width / aspect(for: area, style: style))
    }

    /// Degrees (clockwise) to turn a sleeve print so its "up" follows the sleeve toward the shoulder.
    static func sleeveRotation(slot: SleeveSlot, style: ShirtStyle) -> Double {
        let tilt: Double = style == .classic ? 47 : 55   // from the silhouette's sleeve slope
        return slot == .viewerLeft ? tilt : -tilt
    }

    /// The sleeve print is wrapped around the arm, so it is foreshortened in front/back views.
    static let sleeveForeshortening: CGFloat = 0.78

    // MARK: Side views

    /// Sleeve print as seen face-on from the side.
    static func sideSleeveFrame(for area: Area, in size: CGSize, style: ShirtStyle) -> CGRect {
        let width = size.width * 0.17
        return CGRect(x: size.width * 0.415, y: size.height * 0.12, width: width,
                      height: width / aspect(for: area, style: style))
    }

    /// Width of the strip of front/back print that wraps round to the side.
    static func sideStripWidth(in size: CGSize) -> CGFloat { size.width * 0.09 }

    /// Fraction of the body print shown on the wrap-around strip.
    static let sideStripFraction: CGFloat = 0.6
}
