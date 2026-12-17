import XCTest
import SwiftUI
import ImageIO
@testable import Shirty

@MainActor
final class VNeckStyleTests: XCTestCase {
    private let box = CGSize(width: 1000, height: 1100)
    private var rect: CGRect { CGRect(origin: .zero, size: box) }
    /// V tip depth (fraction of box height), read from the spec.
    private var depth: CGFloat {
        if case let .v(d) = ShirtStyle.vneck.spec.silhouette.frontNeckline { return d }
        XCTFail("vneck front neckline is not a V")
        return 0
    }

    private func path(_ side: ShirtSide) -> Path {
        ShirtShape(style: .vneck, side: side).path(in: rect)
    }

    private func points(_ r: CGRect) -> [CGPoint] {
        [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
         CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY),
         CGPoint(x: r.midX, y: r.midY)]
    }

    func testFrontPrintTopIsBelowVTip() {
        let frame = ShirtTemplate.frame(for: .front, in: box, style: .vneck)
        XCTAssertGreaterThan(frame.minY, (depth + 0.02) * box.height)
    }

    func testBodyPrintsInsideSilhouette() {
        for (area, side) in [(Area.front, ShirtSide.front), (.back, .back)] {
            let frame = ShirtTemplate.frame(for: area, in: box, style: .vneck)
            let p = path(side)
            XCTAssertTrue(rect.contains(frame))
            for pt in points(frame) { XCTAssertTrue(p.contains(pt), "\(area) \(pt)") }
        }
    }

    func testFrontIsVAndBackIsCrew() {
        let probe = CGPoint(x: 500, y: (depth - 0.03) * box.height)
        XCTAssertFalse(path(.front).contains(probe))
        XCTAssertTrue(path(.back).contains(probe))
        // Just below the tip the front is solid.
        XCTAssertTrue(path(.front).contains(CGPoint(x: 500, y: (depth + 0.02) * box.height)))
    }

    func testSleeveFramesInsideSilhouette() {
        let shape = path(.front)
        for area in [Area.leftSleeve, .rightSleeve] {
            for slot in [SleeveSlot.viewerLeft, .viewerRight] {
                let f = ShirtTemplate.sleeveFrame(for: area, slot: slot, in: box, style: .vneck)
                let angle = ShirtTemplate.sleeveRotation(slot: slot, style: .vneck) * .pi / 180
                let corners = [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                               CGPoint(x: f.minX, y: f.maxY), CGPoint(x: f.maxX, y: f.maxY)]
                // The print's "up" (0, -1) rotated by the angle must point toward the body centre line
                // (the sleeve runs up toward the shoulder), which pins the rotation sign.
                let upX = sin(angle)
                let towardBody = box.width / 2 - f.midX
                XCTAssertGreaterThan(upX * towardBody, 0, "\(area) \(slot) rotation sign")
                for c in corners {
                    let dx = (c.x - f.midX) * ShirtTemplate.sleeveForeshortening
                    let dy = c.y - f.midY
                    let q = CGPoint(x: f.midX + dx * cos(angle) - dy * sin(angle),
                                    y: f.midY + dx * sin(angle) + dy * cos(angle))
                    XCTAssertTrue(shape.contains(q), "\(area) \(slot) corner \(q)")
                }
            }
        }
    }

    func testFrontPrintClearsHem() {
        let spec = ShirtStyle.vneck.spec
        let frame = ShirtTemplate.frame(for: .front, in: box, style: .vneck)
        XCTAssertLessThan(frame.maxY, (spec.silhouette.body.hemY - 0.05) * box.height)
    }

    func testSnapshotsAllSides() throws {
        let shirt = RGBAColor(red: 0.85, green: 0.9, blue: 0.95)
        var design = Design(name: "V", shirtColor: shirt, style: .vneck)
        for area in Area.allCases {
            design.layers[area] = [Layer(content: .text(TextSpec(string: area.title)))]
        }
        let width: CGFloat = 800
        let height = Int(width * ShirtTemplate.aspectHeightOverWidth(for: .vneck))
        for side in ShirtSide.allCases {
            let data = try XCTUnwrap(Exporter.mockupPNG(design: design, side: side, width: width))
            let a = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            a.name = "vneck-\(side.rawValue)"
            a.lifetime = .keepAlways
            add(a)

            let src = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
            let img = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
            XCTAssertEqual(img.width, Int(width))
            XCTAssertEqual(Double(img.height), Double(height), accuracy: 1)

            // Draw into a known RGBA8 buffer to read pixels.
            var buf = [UInt8](repeating: 0, count: img.width * img.height * 4)
            let ctx = try XCTUnwrap(CGContext(data: &buf, width: img.width, height: img.height,
                                              bitsPerComponent: 8, bytesPerRow: img.width * 4,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: img.width, height: img.height))
            func px(_ x: Int, _ y: Int) -> [Int] {
                let i = (y * img.width + x) * 4
                return [Int(buf[i]), Int(buf[i + 1]), Int(buf[i + 2]), Int(buf[i + 3])]
            }
            // A point on the torso well below any print, left of centre, is opaque shirt.
            let centre = px(img.width / 2, Int(Double(img.height) * 0.85))
            XCTAssertEqual(centre[3], 255, "\(side) centre not opaque")

            if side == .front {
                let shirtPx = px(img.width / 2 - 150, Int(Double(img.height) * 0.85))
                XCTAssertEqual(shirtPx[3], 255, "reference shirt pixel not opaque")
                let frame = ShirtTemplate.frame(for: .front, in: CGSize(width: img.width, height: img.height), style: .vneck)
                var differs = false
                for y in Int(frame.minY)..<Int(frame.maxY) where !differs {
                    for x in Int(frame.minX)..<Int(frame.maxX) {
                        let p = px(x, y)
                        if p[3] == 255, abs(p[0] - shirtPx[0]) + abs(p[1] - shirtPx[1]) + abs(p[2] - shirtPx[2]) > 60 { differs = true; break }
                    }
                }
                XCTAssertTrue(differs, "front print area is blank")
            }
        }
    }
}
