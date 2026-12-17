import XCTest
import SwiftUI
import ImageIO
@testable import Shirty

@MainActor
final class TankStyleTests: XCTestCase {
    private let box = CGSize(width: 1000, height: 1100)
    private var spec: StyleSpec { ShirtStyle.tank.spec }
    private var rect: CGRect { CGRect(origin: .zero, size: box) }

    private func path(isBack: Bool) -> Path {
        SilhouetteBuilder.frontBackPath(spec.silhouette, isBack: isBack, in: rect)
    }

    /// A point in unit coordinates scaled to the box.
    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * box.width, y: y * box.height) }

    private var neckL: CGFloat { 0.5 - spec.silhouette.neckHalfWidth }
    private var tip: CGPoint { spec.silhouette.shoulderTip }
    private var underarmY: CGFloat { tip.y + armholeDepth }
    private var armholeDepth: CGFloat {
        if case let .none(d) = spec.silhouette.sleeve { return d }
        XCTFail("tank must be sleeveless"); return 0
    }

    // MARK: Print frame

    func testBodyPrintFrameInsideSilhouetteOnBothSides() {
        let f = ShirtTemplate.frame(for: .front, in: box, style: .tank)
        XCTAssertEqual(ShirtTemplate.frame(for: .back, in: box, style: .tank), f)
        let points = [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                      CGPoint(x: f.minX, y: f.maxY), CGPoint(x: f.maxX, y: f.maxY),
                      CGPoint(x: f.midX, y: f.midY), CGPoint(x: f.midX, y: f.minY)]
        for isBack in [false, true] {
            let shape = path(isBack: isBack)
            for pt in points { XCTAssertTrue(shape.contains(pt), "\(pt) back=\(isBack)") }
        }
    }

    func testPrintClearsScoopAndArmholes() {
        let f = ShirtTemplate.frame(for: .front, in: box, style: .tank)
        let s = spec.silhouette
        // Low point of the scoop (quad curve midpoint).
        let scoopLow = s.neckY + SilhouetteBuilder.scoopDepth / 2
        let margin = f.minY / box.height - scoopLow
        XCTAssertGreaterThan(margin, 0.05)
        let front = path(isBack: false)
        // Just above the print top at the centre is the neck notch, i.e. outside the shirt.
        XCTAssertFalse(front.contains(p(0.5, scoopLow - 0.02)))
        XCTAssertTrue(front.contains(CGPoint(x: f.midX, y: f.minY - 0.005 * box.height)))
        // A band beside each print edge at the print's top corner is still garment (armhole is clear).
        XCTAssertTrue(front.contains(CGPoint(x: f.minX - 0.01 * box.width, y: f.minY)))
        XCTAssertTrue(front.contains(CGPoint(x: f.maxX + 0.01 * box.width, y: f.minY)))
        // Print is symmetric about the shirt centre.
        XCTAssertEqual(f.midX, box.width / 2, accuracy: 0.001)
    }

    // MARK: Armholes and straps

    /// Smallest x (unit coordinates) that is inside the shape on the row at unit y, scanning from the left.
    private func leftmostInside(_ shape: Path, y: CGFloat) -> CGFloat? {
        var x: CGFloat = 0.05
        while x < 0.5 {
            if shape.contains(p(x, y)) { return x }
            x += 0.002
        }
        return nil
    }

    func testArmholesAreRealCutsIntoTheBody() {
        let s = spec.silhouette
        let underarmX = 0.5 - s.body.underarmHalfWidth
        let midY = tip.y + armholeDepth / 2
        for isBack in [false, true] {
            let shape = path(isBack: isBack)
            // Points just inside the straight body line, in the armhole's upper and lower half: cut away.
            XCTAssertFalse(shape.contains(p(underarmX + 0.01, midY)))
            XCTAssertFalse(shape.contains(p(underarmX + 0.01, underarmY - 0.06)))
            XCTAssertFalse(shape.contains(p(1 - underarmX - 0.01, midY)))
            XCTAssertFalse(shape.contains(p(1 - underarmX - 0.01, underarmY - 0.06)))
            // Measure the deepest cut over the armhole rows: 0.05 to 0.09 of the shirt width.
            var cut: CGFloat = 0
            var y = tip.y + 0.03
            while y < underarmY - 0.01 {
                if let x = leftmostInside(shape, y: y) { cut = max(cut, x - underarmX) }
                y += 0.01
            }
            XCTAssertGreaterThan(cut, 0.05)
            XCTAssertLessThan(cut, 0.09)
            // Below the underarm the side is solid garment right up to the body edge.
            XCTAssertTrue(shape.contains(p(underarmX + 0.01, underarmY + 0.05)))
            XCTAssertTrue(shape.contains(p(underarmX + 0.01, s.body.hemY - 0.05)))
        }
    }

    func testStrapsAreNarrowAndInsideTheBody() {
        let s = spec.silhouette
        let underarmX = 0.5 - s.body.underarmHalfWidth
        let bodyWidth = 2 * s.body.underarmHalfWidth
        let strapWidth = neckL - tip.x
        XCTAssertGreaterThan(strapWidth, 0.05)                   // still a usable strap
        XCTAssertLessThan(strapWidth, 0.25 * bodyWidth)          // clearly narrower than the body
        XCTAssertGreaterThanOrEqual(tip.x - underarmX, 0.03)     // outer edge well inside the underarm x
        let strapX = (neckL + tip.x) / 2
        let strapY = (s.neckY + tip.y) / 2 + 0.015
        for isBack in [false, true] {
            let shape = path(isBack: isBack)
            XCTAssertTrue(shape.contains(p(strapX, strapY)))
            XCTAssertTrue(shape.contains(p(1 - strapX, strapY)))
            // Outside the strap's outer edge at shoulder height: no garment, even though it is within the body width.
            XCTAssertFalse(shape.contains(p(underarmX + 0.01, tip.y + 0.03)))
            XCTAssertFalse(shape.contains(p(1 - underarmX - 0.01, tip.y + 0.03)))
            XCTAssertFalse(shape.contains(p(0.5, s.neckY + 0.02)))   // neck opening
            // At shoulder height the garment starts at the strap, not at the body edge.
            let left = leftmostInside(shape, y: tip.y + 0.02)
            XCTAssertNotNil(left)
            XCTAssertGreaterThanOrEqual((left ?? 0) - underarmX, 0.02)
        }
    }

    func testBackNeckIsShallowerThanFront() {
        let s = spec.silhouette
        let frontLow = s.neckY + SilhouetteBuilder.scoopDepth / 2
        let backLow = s.neckY + SilhouetteBuilder.crewDepth / 2
        XCTAssertLessThan(backLow, frontLow)
        let probe = p(0.5, (frontLow + backLow) / 2)
        XCTAssertTrue(path(isBack: true).contains(probe))
        XCTAssertFalse(path(isBack: false).contains(probe))
    }

    // MARK: Areas and export

    func testOnlyFrontAndBackAreAvailable() throws {
        XCTAssertEqual(spec.areas, [.front, .back])
        var design = Design(name: "Tank", style: .tank)
        for area in Area.allCases { design.add(Layer(content: .text(TextSpec(string: "x"))), to: area) }
        XCTAssertNil(Exporter.areaPNG(design: design, area: .leftSleeve))
        XCTAssertNil(Exporter.areaPNG(design: design, area: .rightSleeve))
        let urls = try Exporter.exportAll(design: design)
        let names = urls.map(\.lastPathComponent).sorted()
        XCTAssertEqual(names.filter { $0.contains("print") }, ["Tank-print-back.png", "Tank-print-front.png"])
        XCTAssertFalse(names.contains { $0.lowercased().contains("sleeve") })
    }

    func testBodyPrintExportSize() throws {
        var design = Design(name: "Tank", style: .tank)
        design.add(Layer(content: .text(TextSpec(string: "x"))), to: .front)
        for area in [Area.front, .back] {
            let data = try XCTUnwrap(Exporter.areaPNG(design: design, area: area))
            let image = try decode(data)
            XCTAssertEqual(image.width, 3600)
            XCTAssertEqual(image.height, 4800)
        }
    }

    // MARK: Snapshots

    private struct Pixels {
        let width: Int, height: Int
        let data: [UInt8]   // RGBA, premultiplied, top row first
        func rgba(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
            let i = (y * width + x) * 4
            return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]), Int(data[i + 3]))
        }
    }

    private func decode(_ data: Data) throws -> CGImage {
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        return try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
    }

    private func pixels(_ image: CGImage) throws -> Pixels {
        var buffer = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ok: Bool = buffer.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return true
        }
        XCTAssertTrue(ok)
        return Pixels(width: image.width, height: image.height, data: buffer)
    }

    private func render(_ design: Design, _ side: ShirtSide, width: CGFloat) throws -> (Data, Pixels) {
        let data = try XCTUnwrap(Exporter.mockupPNG(design: design, side: side, width: width), "\(side)")
        return (data, try pixels(try decode(data)))
    }

    private let red = RGBAColor(red: 1, green: 0, blue: 0)

    private func redCount(_ px: Pixels) -> Int {
        var n = 0
        for i in stride(from: 0, to: px.data.count, by: 4)
        where px.data[i + 3] == 255 && px.data[i] > 200 && px.data[i + 1] < 80 && px.data[i + 2] < 80 { n += 1 }
        return n
    }

    private func textDesign(sleeves: Bool) -> Design {
        var design = Design(name: "Tank", shirtColor: .white, style: .tank)
        var front = Layer(content: .text(TextSpec(string: "TANK", color: .black))); front.transform.scale = 0.9
        var back = Layer(content: .text(TextSpec(string: "BACK", color: .black))); back.transform.scale = 0.9
        design.add(front, to: .front)
        design.add(back, to: .back)
        if sleeves {
            for area in [Area.leftSleeve, .rightSleeve] {
                var l = Layer(content: .text(TextSpec(string: "SLEEVE", color: red))); l.transform.scale = 0.9
                design.add(l, to: area)
            }
        }
        return design
    }

    func testFourSideSnapshots() throws {
        let width: CGFloat = 1000
        let size = CGSize(width: width, height: CGFloat(Int(width * spec.aspectHeightOverWidth)))
        let design = textDesign(sleeves: true)
        let printFrame = ShirtTemplate.frame(for: .front, in: size, style: .tank)
        for side in ShirtSide.allCases {
            let (data, px) = try render(design, side, width: width)
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            attachment.name = "tank-\(side.rawValue)"
            attachment.lifetime = .keepAlways
            add(attachment)

            XCTAssertEqual(px.width, Int(size.width))
            XCTAssertEqual(px.height, Int(size.height))
            XCTAssertEqual(px.rgba(px.width / 2, px.height / 2).a, 255, "\(side) centre opaque")
            var ink = 0
            for i in stride(from: 0, to: px.data.count, by: 4)
            where px.data[i + 3] == 255 && px.data[i] < 100 && px.data[i + 1] < 100 && px.data[i + 2] < 100 { ink += 1 }
            XCTAssertGreaterThan(ink, 500, "\(side) shows print")
            if side == .front || side == .back {
                var differs = false
                for y in Int(printFrame.minY)..<Int(printFrame.maxY) where !differs {
                    for x in Int(printFrame.minX)..<Int(printFrame.maxX) {
                        let q = px.rgba(x, y)
                        if q.a == 255 && q.r < 100 && q.g < 100 && q.b < 100 { differs = true; break }
                    }
                }
                XCTAssertTrue(differs, "\(side) print frame blank")
            }
        }
    }

    /// Hidden sleeve layers change nothing: every side renders identically with and without them.
    func testHiddenSleeveLayersDoNotChangeAnyRender() throws {
        let with = textDesign(sleeves: true)
        let without = textDesign(sleeves: false)
        for side in ShirtSide.allCases {
            let a = try render(with, side, width: 600).1
            let b = try render(without, side, width: 600).1
            XCTAssertEqual(a.width, b.width)
            XCTAssertTrue(a.data == b.data, "\(side) differs with hidden sleeve layers")
            XCTAssertEqual(redCount(a), 0)
        }
    }

    /// Positive control for the check above: the same red text on the front is visible.
    func testRedTextOnFrontIsDetected() throws {
        var design = Design(name: "Tank", shirtColor: .white, style: .tank)
        var l = Layer(content: .text(TextSpec(string: "SLEEVE", color: red))); l.transform.scale = 0.9
        design.add(l, to: .front)
        XCTAssertGreaterThan(redCount(try render(design, .front, width: 600).1), 200)
        // And the sleeve-only version of that design differs from the empty design on no side.
        let empty = Design(name: "Tank", shirtColor: .white, style: .tank)
        XCTAssertTrue(try render(empty, .front, width: 600).1.data != (try render(design, .front, width: 600).1.data))
    }

    /// Sleeve layers are hidden, never deleted: they survive saving and a style switch.
    func testSleeveLayersSurviveCodableAndStyleSwitch() throws {
        let design = textDesign(sleeves: true)
        let ids = design.layers(in: .leftSleeve).map(\.id)
        XCTAssertEqual(ids.count, 1)
        let decoded = try JSONDecoder().decode(Design.self, from: JSONEncoder().encode(design))
        XCTAssertEqual(decoded.layers(in: .leftSleeve).map(\.id), ids)
        XCTAssertEqual(decoded.layers(in: .rightSleeve).count, 1)
        var switched = decoded
        switched.style = .classic
        XCTAssertEqual(switched.layers(in: .leftSleeve), design.layers(in: .leftSleeve))
        switched.style = .tank
        XCTAssertEqual(switched.layers(in: .leftSleeve), design.layers(in: .leftSleeve))
        switched.style = .classic
        XCTAssertEqual(switched.layers(in: .leftSleeve), design.layers(in: .leftSleeve))
        // On classic the sleeve is visible again.
        XCTAssertTrue(ShirtTemplate.isAvailable(.leftSleeve, style: .classic))
        XCTAssertGreaterThan(redCount(try render(switched, .front, width: 600).1), 20)
    }
}
