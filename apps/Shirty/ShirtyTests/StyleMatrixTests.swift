import XCTest
import ImageIO
@testable import Shirty

@MainActor
final class StyleMatrixTests: XCTestCase {
    private let width: CGFloat = 300

    private func sampleDesign(_ style: ShirtStyle) -> Design {
        var design = Design(name: "M-\(style.rawValue)", shirtColor: .white, style: style)
        // Text on every area, including ones the style hides (kept, not rendered).
        for area in Area.allCases {
            design.add(Layer(content: .text(TextSpec(string: area.title))), to: area)
        }
        return design
    }

    private func decode(_ data: Data) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private func alpha(of image: CGImage, x: Int, y: Int) -> UInt8? {
        var pixel = [UInt8](repeating: 0, count: 4)
        let space = CGColorSpaceCreateDeviceRGB()
        let ok = pixel.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
            return true
        }
        return ok ? pixel[3] : nil
    }

    func testMatrixRendersEveryStyleAndSide() throws {
        var fronts: [ShirtStyle: Data] = [:]
        for style in ShirtStyle.allCases {
            let design = sampleDesign(style)
            let expectedHeight = Int((width * ShirtTemplate.aspectHeightOverWidth(for: style)).rounded())
            for side in ShirtSide.allCases {
                let name = "matrix-\(style.rawValue)-\(side.rawValue)"
                let data = try XCTUnwrap(Exporter.mockupPNG(design: design, side: side, width: width), name)
                let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
                attachment.name = name
                attachment.lifetime = .keepAlways
                add(attachment)
                let image = try XCTUnwrap(decode(data), name)
                XCTAssertEqual(image.width, Int(width), name)
                XCTAssertEqual(image.height, expectedHeight, name)
                let a = try XCTUnwrap(alpha(of: image, x: image.width / 2, y: image.height / 2), name)
                XCTAssertEqual(a, 255, "centre pixel opaque: \(name)")
                if side == .front { fronts[style] = data }
            }
        }
        let styles = ShirtStyle.allCases
        for i in styles.indices {
            for j in styles.indices where j > i {
                XCTAssertNotEqual(fronts[styles[i]], fronts[styles[j]], "\(styles[i]) and \(styles[j]) render identically")
            }
        }
    }

    func testAllSevenStylesVisibleInPickerAndRoundTrip() throws {
        XCTAssertEqual(ShirtStyle.allCases.count, 7)
        for style in ShirtStyle.allCases {
            XCTAssertTrue(style.spec.showsInPicker, "\(style)")
            let design = sampleDesign(style)
            let decoded = try JSONDecoder().decode(Design.self, from: JSONEncoder().encode(design))
            XCTAssertEqual(decoded.style, style)
            XCTAssertEqual(decoded, design)
        }
        XCTAssertEqual(StylePickerModel.visibleStyles(current: .classic), ShirtStyle.allCases)
    }

    func testExportAllOnlyForAvailableAreas() throws {
        for style in ShirtStyle.allCases {
            let design = sampleDesign(style)
            let urls = try Exporter.exportAll(design: design)
            defer { urls.forEach { try? FileManager.default.removeItem(at: $0) } }
            let base = Exporter.fileSafe(design.name)
            var expected = ShirtSide.allCases.map { "\(base)-mockup-\($0.rawValue).png" }
            expected += ShirtTemplate.areas(for: style).map { "\(base)-print-\($0.rawValue).png" }
            XCTAssertEqual(urls.map(\.lastPathComponent).sorted(), expected.sorted(), "\(style)")
        }
    }
}
