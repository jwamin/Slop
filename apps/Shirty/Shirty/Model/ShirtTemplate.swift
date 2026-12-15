import CoreGraphics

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
}
