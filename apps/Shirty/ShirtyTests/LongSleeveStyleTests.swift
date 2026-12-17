import XCTest
import SwiftUI
import ImageIO
@testable import Shirty

@MainActor
final class LongSleeveStyleTests: XCTestCase {
    let style = ShirtStyle.longSleeve
    var box: CGSize { CGSize(width: 1000, height: 1000 * ShirtTemplate.aspectHeightOverWidth(for: style)) }
    var rect: CGRect { CGRect(origin: .zero, size: box) }

    func testSleevePrintSizeAndAspect() {
        let s = ShirtTemplate.printSize(for: .leftSleeve, style: style)
        XCTAssertEqual(s, CGSize(width: 1050, height: 4500))
        XCTAssertEqual(ShirtTemplate.printSize(for: .rightSleeve, style: style), s)
        XCTAssertEqual(ShirtTemplate.aspect(for: .leftSleeve, style: style), 1050.0 / 4500.0, accuracy: 1e-9)
        XCTAssertEqual(ShirtTemplate.printSize(for: .front, style: style), CGSize(width: 4500, height: 5400))
    }

    func testTiltMatchesSleeveGeometry() {
        let derived = LongSleeveStyle.axisTiltDegrees
        XCTAssertEqual(derived, 9.9, accuracy: 0.1)
        let l = ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: style)
        let r = ShirtTemplate.sleeveRotation(slot: .viewerRight, style: style)
        XCTAssertEqual(l, -r)
        XCTAssertEqual(abs(l), derived, accuracy: 0.3)
    }

    func testSleeveFrameStaysInsideSilhouetteAfterTransform() {
        let outline = ShirtShape(style: style, side: .front).path(in: rect)
        for slot in [SleeveSlot.viewerLeft, .viewerRight] {
            let f = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: slot, in: box, style: style)
            let rot = ShirtTemplate.sleeveRotation(slot: slot, style: style) * .pi / 180
            let c = CGPoint(x: f.midX, y: f.midY)
            let t = CGAffineTransform(translationX: c.x, y: c.y)
                .rotated(by: rot)
                .scaledBy(x: ShirtTemplate.sleeveForeshortening, y: 1)
                .translatedBy(x: -c.x, y: -c.y)
            let pts = [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                       CGPoint(x: f.maxX, y: f.maxY), CGPoint(x: f.minX, y: f.maxY), c]
            for p in pts {
                let q = p.applying(t)
                XCTAssertTrue(outline.contains(q), "\(slot) point \(q) outside silhouette")
            }
        }
    }

    func testSleeveIsLongAndContainsPointNearCuff() {
        let outline = ShirtShape(style: style, side: .front).path(in: rect)
        let outer = LongSleeveStyle.cuffOuter, inner = LongSleeveStyle.cuffInner
        // A point just above the cuff edge, midway across it.
        let p = CGPoint(x: (outer.x + inner.x) / 2 * box.width, y: ((outer.y + inner.y) / 2 - 0.03) * box.height)
        XCTAssertTrue(outline.contains(p))
        XCTAssertTrue(outline.contains(CGPoint(x: (1 - (outer.x + inner.x) / 2) * box.width, y: p.y)))
        XCTAssertGreaterThan(outer.y, style.spec.silhouette.body.underarmY + 0.4)
        XCTAssertLessThan(outer.y, style.spec.silhouette.body.hemY)
    }

    func testSideSleevePrintInsideTrapezoidAndAboveHem() throws {
        let side = style.spec.side
        let sl = try XCTUnwrap(side.sleeve)
        var trap = Path()
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * box.width, y: y * box.height) }
        trap.move(to: pt(0.5 - sl.topHalfWidth, sl.topY))
        trap.addLine(to: pt(0.5 + sl.topHalfWidth, sl.topY))
        trap.addLine(to: pt(0.5 + sl.bottomHalfWidth, sl.bottomY))
        trap.addLine(to: pt(0.5 - sl.bottomHalfWidth, sl.bottomY))
        trap.closeSubpath()
        for area in [Area.leftSleeve, .rightSleeve] {
            let f = ShirtTemplate.sideSleeveFrame(for: area, in: box, style: style)
            for p in [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                      CGPoint(x: f.maxX, y: f.maxY), CGPoint(x: f.minX, y: f.maxY)] {
                XCTAssertTrue(trap.contains(p), "side print corner \(p) outside sleeve trapezoid")
            }
            XCTAssertLessThan(f.maxY, side.hemY * box.height)
        }
        XCTAssertLessThan(sl.bottomY, side.hemY)
    }

    func testSleeveAreaExportIs1050x4500() throws {
        let data = try XCTUnwrap(Exporter.areaPNG(design: Design(style: style), area: .leftSleeve))
        let src = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
        XCTAssertEqual(img.width, 1050)
        XCTAssertEqual(img.height, 4500)
    }

    func testMockupSnapshots() throws {
        func text(_ s: String, y: Double, scale: Double = 0.8, rotation: Double = 0) -> Layer {
            Layer(content: .text(TextSpec(string: s, color: RGBAColor(red: 0.85, green: 0.1, blue: 0.1))),
                  transform: LayerTransform(x: 0.5, y: y, scale: scale, rotation: rotation))
        }
        var d = Design(name: "Snap", shirtColor: RGBAColor(red: 0.85, green: 0.9, blue: 0.95), style: style)
        for area in Area.allCases {
            if area == .front || area == .back {
                d.add(text("LONG", y: 0.35), to: area)
                d.add(text("SLEEVE", y: 0.6), to: area)
            } else {
                for (i, y) in [0.1, 0.3, 0.5, 0.7, 0.9].enumerated() {
                    d.add(text("RUN \(i)", y: y, scale: 0.95, rotation: 90), to: area)
                }
                d.add(text("EDGE", y: 0.02, scale: 1.4), to: area)
                d.add(text("EDGE", y: 0.98, scale: 1.4), to: area)
            }
        }
        for side in ShirtSide.allCases {
            let data = try XCTUnwrap(Exporter.mockupPNG(design: d, side: side, width: 1000))
            let a = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            a.name = "longsleeve-\(side.rawValue)"
            a.lifetime = .keepAlways
            add(a)
        }
    }
}
