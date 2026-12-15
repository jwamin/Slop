import CoreGraphics

/// Geometry of the shirt and its print areas. Single source of truth for the
/// editor, mockup, export, and (later) mapping area textures onto a 3D model.
enum ShirtTemplate {
    /// Height / width of the shirt silhouette box.
    static let aspectHeightOverWidth: CGFloat = 1.1

    /// Print resolution in pixels.
    static func printSize(for area: Area) -> CGSize {
        switch area {
        case .front, .back: CGSize(width: 4500, height: 5400)
        case .leftSleeve, .rightSleeve: CGSize(width: 1200, height: 1200)
        }
    }

    /// Width / height of an area's print canvas.
    static func aspect(for area: Area) -> CGFloat {
        let s = printSize(for: area)
        return s.width / s.height
    }

    /// Top-left origin (normalised to shirt width/height) and width (fraction of shirt width).
    /// Height follows from the print aspect ratio.
    private static func placement(for area: Area) -> (x: CGFloat, y: CGFloat, width: CGFloat) {
        switch area {
        case .front, .back: (0.30, 0.17, 0.40)
        case .leftSleeve: (0.05, 0.15, 0.12)
        case .rightSleeve: (0.83, 0.15, 0.12)
        }
    }

    /// Frame of an area inside a shirt box of the given size.
    static func frame(for area: Area, in size: CGSize) -> CGRect {
        let p = placement(for: area)
        let w = size.width * p.width
        return CGRect(x: size.width * p.x, y: size.height * p.y, width: w, height: w / aspect(for: area))
    }
}
