import XCTest
import SwiftUI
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

    func testSeamsPresentOnFrontAndBackOnly() {
        XCTAssertFalse(ShirtSeamsShape(style: .raglan, side: .front).path(in: rect).isEmpty)
        XCTAssertFalse(ShirtSeamsShape(style: .raglan, side: .back).path(in: rect).isEmpty)
        XCTAssertTrue(ShirtSeamsShape(style: .raglan, side: .left).path(in: rect).isEmpty)
        XCTAssertTrue(ShirtSeamsShape(style: .raglan, side: .right).path(in: rect).isEmpty)
        XCTAssertEqual(seamSegments(.front).count, 2)
    }

    func testSeamPointsInsideSilhouetteBounds() {
        let bounds = ShirtShape(style: .raglan, side: .front).path(in: rect).boundingRect
        for p in samples(.front) { XCTAssertTrue(bounds.insetBy(dx: -0.5, dy: -0.5).contains(p), "\(p)") }
    }

    func testSleeveFrameCentresInsideSilhouette() {
        let path = ShirtShape(style: .raglan, side: .front).path(in: rect)
        for slot in [SleeveSlot.viewerLeft, .viewerRight] {
            let f = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: slot, in: box, style: .raglan)
            XCTAssertTrue(path.contains(CGPoint(x: f.midX, y: f.midY)), "\(slot)")
        }
    }

    func testPrintFramesClearOfSeams() {
        let seam = samples(.front)
        // Sleeve frames, rotated by the style tilt, and ignoring the wrap foreshortening (conservative).
        for slot in [SleeveSlot.viewerLeft, .viewerRight] {
            let f = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: slot, in: box, style: .raglan)
            let poly = corners(f, rotation: ShirtTemplate.sleeveRotation(slot: slot, style: .raglan))
            for p in seam { XCTAssertFalse(contains(poly, p), "seam crosses sleeve frame \(slot) at \(p)") }
            // The frame sits wholly on the outer side of its seam (away from the body centre).
            let outward: (CGPoint) -> Bool = { slot == .viewerLeft ? $0.x < 500 : $0.x > 500 }
            XCTAssertTrue(poly.allSatisfy(outward))
        }
        let body = ShirtTemplate.frame(for: .front, in: box, style: .raglan)
        for p in seam { XCTAssertFalse(body.contains(p), "seam crosses body frame at \(p)") }
        // Body frame stays inside the silhouette.
        let path = ShirtShape(style: .raglan, side: .front).path(in: rect)
        for c in corners(body, rotation: 0) { XCTAssertTrue(path.contains(c)) }
    }

    func testTiltOppositeOnTheTwoSides() {
        let l = ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: .raglan)
        let r = ShirtTemplate.sleeveRotation(slot: .viewerRight, style: .raglan)
        XCTAssertEqual(l, -r)
        XCTAssertNotEqual(l, 0)
    }

    func testPrintSizesAndAspect() {
        let spec = ShirtStyle.raglan.spec
        XCTAssertEqual(spec.sleevePrintSize, CGSize(width: 1200, height: 1200))
        XCTAssertEqual(spec.bodyPrintSize, CGSize(width: 4500, height: 5400))
        for area in Area.allCases {
            let f = ShirtTemplate.frame(for: area, in: box, style: .raglan)
            let s = ShirtTemplate.printSize(for: area, style: .raglan)
            XCTAssertEqual(f.width / f.height, s.width / s.height, accuracy: 1e-9)
        }
        XCTAssertFalse(spec.silhouette.seams.isEmpty)
    }

    @MainActor
    func testSnapshots() throws {
        var design = Design(name: "Raglan", shirtColor: RGBAColor(red: 0.9, green: 0.9, blue: 0.9, alpha: 1), style: .raglan)
        for area in Area.allCases {
            var t = LayerTransform(); t.scale = 0.8
            design.add(Layer(content: .text(TextSpec(string: area.rawValue)), transform: t), to: area)
        }
        for side in [ShirtSide.front, .back, .left, .right] {
            let data = try XCTUnwrap(Exporter.mockupPNG(design: design, side: side, width: 1000))
            let a = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            a.name = "raglan-\(side.rawValue)"
            a.lifetime = .keepAlways
            add(a)
        }
    }
}
