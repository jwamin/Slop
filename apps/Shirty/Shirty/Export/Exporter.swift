import SwiftUI
import ImageIO
import UniformTypeIdentifiers

/// Renders designs to PNG through the same views the editor uses.
@MainActor
enum Exporter {
    /// Transparent, print-resolution PNG of one area (sizes from `ShirtTemplate.printSize`).
    /// Returns nil for an area the design's style does not have.
    static func areaPNG(design: Design, area: Area) -> Data? {
        guard ShirtTemplate.isAvailable(area, style: design.style) else { return nil }
        let size = ShirtTemplate.printSize(for: area, style: design.style)
        let view = AreaCanvasView(design: design, area: area)
            .frame(width: size.width, height: size.height)
            .environment(\.displayScale, 1)
        return png(view)
    }

    /// Shirt mockup (coloured shirt with the visible areas) on a transparent background.
    static func mockupPNG(design: Design, side: ShirtSide, width: CGFloat = 2000) -> Data? {
        let view = ShirtMockupView(design: design, side: side)
            .frame(width: width, height: width * ShirtTemplate.aspectHeightOverWidth(for: design.style))
            .environment(\.displayScale, 1)
        return png(view)
    }

    /// Writes mockups plus a PNG for every area that has layers into a fresh temp folder.
    static func exportAll(design: Design) throws -> [URL] {
        let folder = URL.temporaryDirectory.appending(path: "Shirty-Export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let base = fileSafe(design.name)
        var urls: [URL] = []

        func write(_ data: Data?, _ suffix: String) throws {
            guard let data else { return }
            let url = folder.appending(path: "\(base)-\(suffix).png")
            try data.write(to: url)
            urls.append(url)
        }

        for side in ShirtSide.allCases {
            try write(mockupPNG(design: design, side: side), "mockup-\(side.rawValue)")
        }
        for area in ShirtTemplate.areas(for: design.style) where !design.layers(in: area).isEmpty {
            try write(areaPNG(design: design, area: area), "print-\(area.rawValue)")
        }
        return urls
    }

    static func fileSafe(_ name: String) -> String {
        let cleaned = name.components(separatedBy: CharacterSet(charactersIn: "/\\:*?\"<>|")).joined(separator: "-")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? "Design" : cleaned
    }

    private static func png<V: View>(_ view: V) -> Data? {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.isOpaque = false
        guard let image = renderer.cgImage else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, image, nil)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}
