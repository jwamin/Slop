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
/// The numbers live in each style's `StyleSpec` (`Shirty/Model/Styles/`).
enum ShirtTemplate {
    /// Height / width of the shirt silhouette box.
    static func aspectHeightOverWidth(for style: ShirtStyle) -> CGFloat {
        style.spec.aspectHeightOverWidth
    }

    // MARK: Available areas

    /// Areas a style can print on. Layers in other areas are kept but hidden.
    static func areas(for style: ShirtStyle) -> [Area] { style.spec.areas }

    static func isAvailable(_ area: Area, style: ShirtStyle) -> Bool {
        style.spec.areas.contains(area)
    }

    /// Print resolution in pixels.
    static func printSize(for area: Area, style: ShirtStyle = .classic) -> CGSize {
        switch area {
        case .front, .back: style.spec.bodyPrintSize
        case .leftSleeve, .rightSleeve: style.spec.sleevePrintSize
        }
    }

    /// Width / height of an area's print canvas.
    static func aspect(for area: Area, style: ShirtStyle = .classic) -> CGFloat {
        let s = printSize(for: area, style: style)
        return s.width / s.height
    }

    /// Top-left origin (normalised to shirt width/height) and width (fraction of shirt width).
    /// Height follows from the print aspect ratio.
    private static func placement(for area: Area, style: ShirtStyle) -> Placement {
        let spec = style.spec
        switch area {
        case .front, .back: return spec.bodyPlacement
        case .leftSleeve: return spec.leftSleevePlacement
        case .rightSleeve: return spec.leftSleevePlacement.mirrored
        }
    }

    private static func rect(_ p: Placement, in size: CGSize, aspect: CGFloat) -> CGRect {
        let w = size.width * p.width
        return CGRect(x: size.width * p.x, y: size.height * p.y, width: w, height: w / aspect)
    }

    /// Frame of an area inside a shirt box of the given size.
    static func frame(for area: Area, in size: CGSize, style: ShirtStyle = .classic) -> CGRect {
        rect(placement(for: area, style: style), in: size, aspect: aspect(for: area, style: style))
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
        let left = style.spec.viewerLeftSleeveFrame
        return rect(slot == .viewerLeft ? left : left.mirrored, in: size, aspect: aspect(for: area, style: style))
    }

    /// Degrees (clockwise) to turn a sleeve print so its "up" follows the sleeve toward the shoulder.
    static func sleeveRotation(slot: SleeveSlot, style: ShirtStyle) -> Double {
        let tilt = style.spec.sleeveTiltDegrees   // explicit per style, from the silhouette's sleeve slope
        return slot == .viewerLeft ? tilt : -tilt
    }

    /// The sleeve print is wrapped around the arm, so it is foreshortened in front/back views.
    static let sleeveForeshortening: CGFloat = 0.78

    // MARK: Side views

    /// Sleeve print as seen face-on from the side. `.zero` for styles without sleeves.
    static func sideSleeveFrame(for area: Area, in size: CGSize, style: ShirtStyle) -> CGRect {
        guard let sleeve = style.spec.side.sleeve else { return .zero }
        return rect(sleeve.printPlacement, in: size, aspect: aspect(for: area, style: style))
    }

    /// Width of the strip of front/back print that wraps round to the side.
    static func sideStripWidth(in size: CGSize, style: ShirtStyle) -> CGFloat {
        size.width * style.spec.side.stripWidth
    }

    /// Left edge of the wrap strip on the viewer-left or viewer-right torso edge.
    static func sideStripX(onViewerLeft: Bool, in size: CGSize, style: ShirtStyle) -> CGFloat {
        let side = style.spec.side
        return size.width * (onViewerLeft ? side.stripLeftX : side.stripRightX)
    }

    /// Fraction of the body print shown on the wrap-around strip.
    static func sideStripFraction(style: ShirtStyle) -> CGFloat { style.spec.side.stripFraction }
}
