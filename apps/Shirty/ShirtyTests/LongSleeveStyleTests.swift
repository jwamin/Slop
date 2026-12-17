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

    /// Sleeve points straight from the spec.
    private func sleevePoints() throws -> (tip: CGPoint, underarm: CGPoint, cuffOuter: CGPoint, cuffInner: CGPoint) {
        let sil = style.spec.silhouette
        guard case let .set(co, ci) = sil.sleeve else { throw XCTSkip("not a set-in sleeve") }
        return (sil.shoulderTip, CGPoint(x: 0.5 - sil.body.underarmHalfWidth, y: sil.body.underarmY), co, ci)
    }

    func testTiltMatchesSleeveGeometry() throws {
        let p = try sleevePoints()
        let top = CGPoint(x: (p.tip.x + p.underarm.x) / 2, y: (p.tip.y + p.underarm.y) / 2)
        let cuff = CGPoint(x: (p.cuffOuter.x + p.cuffInner.x) / 2, y: (p.cuffOuter.y + p.cuffInner.y) / 2)
        let aspect = style.spec.aspectHeightOverWidth
        let expected = atan2(Double(top.x - cuff.x), Double((cuff.y - top.y) * aspect)) * 180 / .pi
        let l = ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: style)
        let r = ShirtTemplate.sleeveRotation(slot: .viewerRight, style: style)
        XCTAssertEqual(l, -r)
        XCTAssertGreaterThan(l, 0)
        XCTAssertEqual(l, expected, accuracy: 0.3)
        XCTAssertLessThan(l, 20, "long sleeve is far less steep than classic's 47")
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

    func testSleeveIsLongAndContainsPointNearCuff() throws {
        let outline = ShirtShape(style: style, side: .front).path(in: rect)
        let p = try sleevePoints()
        let midX = (p.cuffOuter.x + p.cuffInner.x) / 2
        let midY = (p.cuffOuter.y + p.cuffInner.y) / 2 - 0.03
        XCTAssertTrue(outline.contains(CGPoint(x: midX * box.width, y: midY * box.height)))
        XCTAssertTrue(outline.contains(CGPoint(x: (1 - midX) * box.width, y: midY * box.height)))
        let body = style.spec.silhouette.body
        XCTAssertGreaterThan(p.cuffOuter.y, body.underarmY + 0.4)
        XCTAssertLessThan(max(p.cuffOuter.y, p.cuffInner.y), body.hemY)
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
        let shirt = d.shirtColor
        func pixels(_ data: Data) throws -> (w: Int, h: Int, px: [UInt8]) {
            let src = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
            var px = [UInt8](repeating: 0, count: img.width * img.height * 4)
            let ctx = try XCTUnwrap(CGContext(data: &px, width: img.width, height: img.height, bitsPerComponent: 8,
                                              bytesPerRow: img.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
            return (img.width, img.height, px)
        }
        func differs(_ im: (w: Int, h: Int, px: [UInt8]), in r: CGRect) -> Bool {
            let want = [shirt.red, shirt.green, shirt.blue].map { UInt8(($0 * 255).rounded()) }
            for y in Int(r.minY)..<Int(r.maxY) {
                for x in Int(r.minX)..<Int(r.maxX) {
                    let i = (y * im.w + x) * 4
                    guard im.px[i + 3] > 200 else { continue }
                    if zip(want, im.px[i..<i + 3]).contains(where: { abs(Int($0) - Int($1)) > 40 }) { return true }
                }
            }
            return false
        }
        for side in ShirtSide.allCases {
            let data = try XCTUnwrap(Exporter.mockupPNG(design: d, side: side, width: 1000))
            let im = try pixels(data)
            XCTAssertEqual(im.w, 1000)
            XCTAssertEqual(im.h, Int(box.height))
            let centre = (im.h / 2 * im.w + im.w / 2) * 4
            XCTAssertEqual(im.px[centre + 3], 255, "\(side) centre not opaque")
            switch side {
            case .front, .back:
                XCTAssertTrue(differs(im, in: ShirtTemplate.frame(for: side.bodyArea!, in: box, style: style)),
                              "\(side) body print blank")
                let area: Area = side == .front ? .rightSleeve : .leftSleeve   // viewer-left sleeve
                let sf = ShirtTemplate.sleeveFrame(for: area, slot: .viewerLeft, in: box, style: style)
                XCTAssertTrue(differs(im, in: sf.insetBy(dx: -sf.width * 0.3, dy: 0)), "\(side) sleeve print blank")
            case .left, .right:
                let area: Area = side == .left ? .leftSleeve : .rightSleeve
                XCTAssertTrue(differs(im, in: ShirtTemplate.sideSleeveFrame(for: area, in: box, style: style)),
                              "\(side) sleeve print blank")
            }
            let a = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            a.name = "longsleeve-\(side.rawValue)"
            a.lifetime = .keepAlways
            add(a)
        }
    }
}
