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

    func testArmholesAreCutAwayBesideTheTorso() {
        let s = spec.silhouette
        let underarmX = 0.5 - s.body.underarmHalfWidth
        let midY = tip.y + armholeDepth / 2
        for isBack in [false, true] {
            let shape = path(isBack: isBack)
            // Beside the torso, mid-armhole and at underarm height: outside.
            XCTAssertFalse(shape.contains(p(underarmX - 0.02, midY)))
            XCTAssertFalse(shape.contains(p(underarmX - 0.02, underarmY)))
            XCTAssertFalse(shape.contains(p(1 - underarmX + 0.02, midY)))
            // Same heights inside the torso: inside.
            XCTAssertTrue(shape.contains(p(underarmX + 0.08, midY)))
            XCTAssertTrue(shape.contains(p(underarmX + 0.08, underarmY)))
            // Below the underarm the body edge is solid garment.
            XCTAssertTrue(shape.contains(p(underarmX + 0.02, underarmY + 0.05)))
        }
    }

    func testStrapsAreSymmetricAndAtTheShoulders() {
        let strapX = (neckL + tip.x) / 2
        let strapY = (spec.silhouette.neckY + tip.y) / 2 + 0.015
        XCTAssertGreaterThan(neckL - tip.x, 0.05)   // a usable strap width
        for isBack in [false, true] {
            let shape = path(isBack: isBack)
            XCTAssertTrue(shape.contains(p(strapX, strapY)))
            XCTAssertTrue(shape.contains(p(1 - strapX, strapY)))
            // Outside the outer strap edge and inside the neck opening: no garment.
            XCTAssertFalse(shape.contains(p(tip.x - 0.03, tip.y)))
            XCTAssertFalse(shape.contains(p(0.5, spec.silhouette.neckY + 0.02)))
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

    func testFourSideSnapshots() throws {
        let width: CGFloat = 1000
        let height = Int(width * spec.aspectHeightOverWidth)
        var design = Design(name: "Tank", shirtColor: .white, style: .tank)
        let black = TextSpec(string: "TANK", color: .black)
        var hidden = TextSpec(string: "SLEEVE", color: RGBAColor(red: 1, green: 0, blue: 0))
        hidden.fontName = "Helvetica-Bold"
        var big = Layer(content: .text(black)); big.transform.scale = 0.9
        design.add(big, to: .front)
        var bigBack = Layer(content: .text(TextSpec(string: "BACK", color: .black))); bigBack.transform.scale = 0.9
        design.add(bigBack, to: .back)
        var sleeve = Layer(content: .text(hidden)); sleeve.transform.scale = 0.9
        design.add(sleeve, to: .leftSleeve)
        XCTAssertEqual(design.layers(in: .leftSleeve).count, 1)

        let printFrame = ShirtTemplate.frame(for: .front, in: CGSize(width: width, height: CGFloat(height)), style: .tank)
        for side in ShirtSide.allCases {
            let data = try XCTUnwrap(Exporter.mockupPNG(design: design, side: side, width: width), "\(side)")
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            attachment.name = "tank-\(side.rawValue)"
            attachment.lifetime = .keepAlways
            add(attachment)

            let px = try pixels(try decode(data))
            XCTAssertEqual(px.width, Int(width))
            XCTAssertEqual(px.height, height)
            // Shirt centre is opaque shirt colour (white, or ink if text happens to cover it).
            let c = px.rgba(px.width / 2, px.height / 2)
            XCTAssertEqual(c.a, 255, "\(side) centre opaque")

            // Print ink exists inside the print frame on front/back; sides show the strips.
            var ink = 0
            var red = 0
            for y in 0..<px.height {
                for x in 0..<px.width {
                    let q = px.rgba(x, y)
                    if q.a == 255 && q.r < 100 && q.g < 100 && q.b < 100 { ink += 1 }
                    if q.a > 200 && q.r > 200 && q.g < 80 && q.b < 80 { red += 1 }
                }
            }
            XCTAssertEqual(red, 0, "hidden sleeve text drawn in \(side)")
            XCTAssertGreaterThan(ink, 500, "\(side) shows print")
            if side == .front || side == .back {
                // A pixel inside the print frame differs from the plain shirt colour somewhere along its row band.
                var differs = false
                for y in Int(printFrame.minY)..<Int(printFrame.maxY) {
                    for x in Int(printFrame.minX)..<Int(printFrame.maxX) {
                        let q = px.rgba(x, y)
                        if q.r < 200 { differs = true; break }
                    }
                    if differs { break }
                }
                XCTAssertTrue(differs, "\(side) print frame blank")
                // Where the viewer-left sleeve would sit the image is transparent (no sleeve art).
                let sf = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: .viewerLeft,
                                                   in: CGSize(width: width, height: CGFloat(height)), style: .tank)
                for (x, y) in [(sf.midX, sf.midY), (sf.minX + 5, sf.minY + 5), (sf.maxX - 5, sf.maxY - 5)] {
                    XCTAssertEqual(px.rgba(Int(x), Int(y)).a, 0, "\(side) sleeve spot at \(x),\(y)")
                }
            }
        }
    }
}
