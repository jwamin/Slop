import XCTest
import SwiftUI
import ImageIO
@testable import Shirty

final class RaglanStyleTests: XCTestCase {
    private let box = CGSize(width: 1000, height: 1100)
    private var rect: CGRect { CGRect(origin: .zero, size: box) }

    /// Line segments of the seam path (move/line pairs).
    private func seamSegments(_ side: ShirtSide) -> [(CGPoint, CGPoint)] {
        let p = ShirtSeamsShape(style: .raglan, side: side).path(in: rect)
        var segs: [(CGPoint, CGPoint)] = []
        var start: CGPoint?, last: CGPoint?
        p.forEach { e in
            switch e {
            case .move(let a): start = a; last = a
            case .line(let a): if let l = last { segs.append((l, a)) }; last = a
            default: _ = start
            }
        }
        return segs
    }

    private func samples(_ side: ShirtSide) -> [CGPoint] {
        seamSegments(side).flatMap { a, b in
            (0...200).map { i in
                let t = CGFloat(i) / 200
                return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
            }
        }
    }

    private func corners(_ r: CGRect, rotation degrees: Double) -> [CGPoint] {
        let c = CGPoint(x: r.midX, y: r.midY)
        let a = degrees * .pi / 180
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)].map {
            let dx = $0.x - c.x, dy = $0.y - c.y
            return CGPoint(x: c.x + dx * cos(a) - dy * sin(a), y: c.y + dx * sin(a) + dy * cos(a))
        }
    }

    private func contains(_ poly: [CGPoint], _ p: CGPoint) -> Bool {
        var inside = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    /// Corners of the sleeve print as ShirtMockupView draws them: foreshortened in x, then
    /// rotated about the frame centre.
    private func sleeveCorners(_ slot: SleeveSlot, tilt: Double? = nil) -> [CGPoint] {
        let f = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: slot, in: box, style: .raglan)
        let rot = tilt ?? ShirtTemplate.sleeveRotation(slot: slot, style: .raglan)
        let w = f.width * ShirtTemplate.sleeveForeshortening
        return corners(CGRect(x: f.midX - w / 2, y: f.minY, width: w, height: f.height), rotation: rot)
    }

    private var frontPath: Path { ShirtShape(style: .raglan, side: .front).path(in: rect) }

    func testSeamsOnlyOnFrontAndBack() {
        XCTAssertEqual(seamSegments(.front).count, 2)
        XCTAssertEqual(seamSegments(.back).count, 2)
        XCTAssertTrue(ShirtSeamsShape(style: .raglan, side: .left).path(in: rect).isEmpty)
        XCTAssertTrue(ShirtSeamsShape(style: .raglan, side: .right).path(in: rect).isEmpty)
    }

    func testSeamInteriorLiesInsideSilhouette() {
        let path = frontPath
        for (a, b) in seamSegments(.front) {
            for t in stride(from: CGFloat(0.05), through: 0.95, by: 0.05) {
                let p = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                XCTAssertTrue(path.contains(p), "\(p)")
            }
        }
    }

    func testSleevePrintStaysInsideOutlineWithMargin() {
        let edge = frontPath.strokedPath(StrokeStyle(lineWidth: 8))   // 4 px margin each side
        for slot in [SleeveSlot.viewerLeft, .viewerRight] {
            for c in sleeveCorners(slot) {
                XCTAssertTrue(frontPath.contains(c), "\(slot) corner \(c) outside outline")
                XCTAssertFalse(edge.contains(c), "\(slot) corner \(c) within 4 px of outline")
            }
        }
    }

    func testPrintFramesClearOfSeams() {
        let seam = samples(.front)
        for slot in [SleeveSlot.viewerLeft, .viewerRight] {
            let poly = sleeveCorners(slot)
            for p in seam { XCTAssertFalse(contains(poly, p), "seam crosses sleeve frame \(slot) at \(p)") }
        }
        let body = ShirtTemplate.frame(for: .front, in: box, style: .raglan)
        for p in seam { XCTAssertFalse(body.contains(p), "seam crosses body frame at \(p)") }
        for c in corners(body, rotation: 0) { XCTAssertTrue(frontPath.contains(c)) }
    }

    /// Tilt follows the on-screen sleeve direction (mean of the top edge and the underside,
    /// measured from vertical, box aspect included) and turns the right way.
    func testTiltMatchesSleeveSlope() throws {
        let sil = ShirtStyle.raglan.spec.silhouette
        guard case let .set(cuffOuter, cuffInner) = sil.sleeve else { return XCTFail("expected a set-in sleeve") }
        // Angle from vertical of the direction cuff -> body (up and to the right on the viewer-left sleeve).
        func fromVertical(_ a: CGPoint, _ b: CGPoint) -> Double {
            atan2(Double((b.x - a.x) * box.width), Double((a.y - b.y) * box.height)) * 180 / .pi
        }
        let underarm = CGPoint(x: 0.5 - sil.body.underarmHalfWidth, y: sil.body.underarmY)
        let axis = (fromVertical(cuffOuter, sil.shoulderTip) + fromVertical(cuffInner, underarm)) / 2
        let tilt = ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: .raglan)
        XCTAssertEqual(tilt, axis, accuracy: 3)
        XCTAssertGreaterThan(tilt, 0, "viewer-left print must turn clockwise")
    }

    func testTiltOppositeOnTheTwoSides() {
        let l = ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: .raglan)
        let r = ShirtTemplate.sleeveRotation(slot: .viewerRight, style: .raglan)
        XCTAssertEqual(l, -r)
        XCTAssertEqual(l, ShirtStyle.raglan.spec.sleeveTiltDegrees)
        XCTAssertGreaterThan(l, 0)
    }

    func testSleevePrintFrameIsSquareAndBodyFrameMatchesAspect() {
        let spec = ShirtStyle.raglan.spec
        let sleeve = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: .viewerLeft, in: box, style: .raglan)
        XCTAssertEqual(sleeve.width / sleeve.height, spec.sleevePrintSize.width / spec.sleevePrintSize.height, accuracy: 1e-9)
        let body = ShirtTemplate.frame(for: .front, in: box, style: .raglan)
        XCTAssertEqual(body.width / body.height, spec.bodyPrintSize.width / spec.bodyPrintSize.height, accuracy: 1e-9)
    }

    @MainActor
    func testSnapshots() throws {
        var design = Design(name: "Raglan", shirtColor: RGBAColor(red: 0.9, green: 0.9, blue: 0.9, alpha: 1), style: .raglan)
        for area in Area.allCases {
            var t = LayerTransform(); t.scale = 0.8
            design.add(Layer(content: .text(TextSpec(string: area.rawValue)), transform: t), to: area)
        }
        let shirt = design.shirtColor
        for side in [ShirtSide.front, .back, .left, .right] {
            let data = try XCTUnwrap(Exporter.mockupPNG(design: design, side: side, width: 1000))
            let a = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            a.name = "raglan-\(side.rawValue)"
            a.lifetime = .keepAlways
            add(a)

            let src = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
            XCTAssertEqual(img.width, 1000)
            XCTAssertEqual(img.height, 1100)
            var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
            let ctx = try XCTUnwrap(CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8,
                                              bytesPerRow: img.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
            func pixel(_ x: Int, _ y: Int) -> [UInt8] { Array(px[(y * img.width + x) * 4 ..< (y * img.width + x) * 4 + 4]) }
            XCTAssertEqual(pixel(500, 700)[3], 255, "\(side): shirt centre not opaque")
            if side == .front {
                let f = ShirtTemplate.frame(for: .front, in: box, style: .raglan)
                let base = UInt8((shirt.red * 255).rounded())
                var differs = false
                for y in Int(f.minY)..<Int(f.maxY) where !differs {
                    for x in Int(f.minX)..<Int(f.maxX) {
                        let p = pixel(x, y)
                        if abs(Int(p[0]) - Int(base)) > 60 { differs = true; break }
                    }
                }
                XCTAssertTrue(differs, "front print frame is blank")
            }
        }
    }
}
