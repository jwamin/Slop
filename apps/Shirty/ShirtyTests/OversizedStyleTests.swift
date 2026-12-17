import XCTest
import SwiftUI
import ImageIO
@testable import Shirty

@MainActor final class OversizedStyleTests: XCTestCase {
    private let style = ShirtStyle.oversized
    private var spec: StyleSpec { style.spec }
    private var sil: SilhouetteSpec { spec.silhouette }
    private var box: CGSize { CGSize(width: 1000, height: 1000 * spec.aspectHeightOverWidth) }
    private var rect: CGRect { CGRect(origin: .zero, size: box) }

    private func px(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * box.width, y: p.y * box.height) }
    private func front() -> Path { ShirtShape(style: style, side: .front).path(in: rect) }
    private func back() -> Path { ShirtShape(style: style, side: .back).path(in: rect) }

    /// Distance from a point to the closest point of a polygon outline.
    private func distanceToEdges(_ p: CGPoint, _ poly: [CGPoint]) -> CGFloat {
        var best = CGFloat.infinity
        for i in poly.indices {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            let ab = CGPoint(x: b.x - a.x, y: b.y - a.y)
            let len2 = ab.x * ab.x + ab.y * ab.y
            let t = len2 == 0 ? 0 : max(0, min(1, ((p.x - a.x) * ab.x + (p.y - a.y) * ab.y) / len2))
            best = min(best, hypot(p.x - (a.x + t * ab.x), p.y - (a.y + t * ab.y)))
        }
        return best
    }

    private func polygonContains(_ poly: [CGPoint], _ p: CGPoint) -> Bool {
        var path = Path()
        path.addLines(poly)
        path.closeSubpath()
        return path.contains(p)
    }

    /// The four corners of the sleeve print frame as ShirtMockupView draws them: x scaled by the
    /// foreshortening, then rotated clockwise about the frame centre.
    private func sleeveCorners(slot: SleeveSlot) -> [CGPoint] {
        let f = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: slot, in: box, style: style)
        let theta = ShirtTemplate.sleeveRotation(slot: slot, style: style) * .pi / 180
        return [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].map { sx, sy in
            let x = CGFloat(sx) * f.width / 2 * ShirtTemplate.sleeveForeshortening
            let y = CGFloat(sy) * f.height / 2
            return CGPoint(x: f.midX + x * cos(theta) - y * sin(theta),
                           y: f.midY + x * sin(theta) + y * cos(theta))
        }
    }

    // MARK: Body

    func testBodyPrintSizes() throws {
        XCTAssertEqual(spec.bodyPrintSize, CGSize(width: 4500, height: 5400))
        let data = try XCTUnwrap(Exporter.areaPNG(design: Design(style: style), area: .front))
        let image = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil)).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }
        let cg = try XCTUnwrap(image)
        XCTAssertEqual(cg.width, 4500)
        XCTAssertEqual(cg.height, 5400)
    }

    func testBodyIsWiderThanClassic() {
        let classic = ShirtStyle.classic.spec.silhouette.body
        XCTAssertGreaterThan(sil.body.underarmHalfWidth, classic.underarmHalfWidth + 0.04)
        XCTAssertGreaterThan(sil.body.hemHalfWidth, classic.hemHalfWidth + 0.04)
        XCTAssertGreaterThanOrEqual(sil.body.hemY, classic.hemY)
        // Low underarm.
        XCTAssertGreaterThan(sil.body.underarmY, ShirtStyle.classic.spec.silhouette.body.underarmY + 0.05)
    }

    func testBodyPrintInsideSilhouetteAndClearOfNeck() {
        // Lowest point of the crew neck curve (quad curve midpoint, both ends at neckY).
        let neckBottom = (sil.neckY + (sil.neckY + SilhouetteBuilder.crewDepth)) / 2 * box.height
        for (name, path) in [("front", front()), ("back", back())] {
            let f = ShirtTemplate.frame(for: name == "front" ? .front : .back, in: box, style: style)
            let corners = [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                           CGPoint(x: f.maxX, y: f.maxY), CGPoint(x: f.minX, y: f.maxY),
                           CGPoint(x: f.midX, y: f.midY)]
            for c in corners { XCTAssertTrue(path.contains(c), "\(name) \(c)") }
            // Clear of the neck notch by at least 5% of the box height.
            XCTAssertGreaterThan(f.minY, neckBottom + 0.05 * box.height, name)
            // Clear of the sleeve joins: inside the body edges with a margin, above the hem.
            let bodyLeft = (0.5 - sil.body.underarmHalfWidth) * box.width
            let bodyRight = (0.5 + sil.body.underarmHalfWidth) * box.width
            XCTAssertGreaterThan(f.minX, bodyLeft + 0.05 * box.width, name)
            XCTAssertLessThan(f.maxX, bodyRight - 0.05 * box.width, name)
            XCTAssertLessThan(f.maxY, sil.body.hemY * box.height - 0.02 * box.height, name)
        }
    }

    // MARK: Dropped shoulder

    func testDroppedShoulder() throws {
        let brk = px(try XCTUnwrap(sil.shoulderBreak))
        let tip = px(sil.shoulderTip)
        let neck = px(CGPoint(x: 0.5 - sil.neckHalfWidth, y: sil.neckY))
        let path = front()
        // The seam is below the neck and the shoulder keeps falling out to the arm.
        XCTAssertGreaterThan(brk.y, neck.y + 0.02 * box.height)
        XCTAssertGreaterThan(tip.y, brk.y + 0.02 * box.height)
        // Shoulder tip is well outboard of the body edge: the arm hangs from the dropped seam.
        let underarm = px(CGPoint(x: 0.5 - sil.body.underarmHalfWidth, y: sil.body.underarmY))
        XCTAssertLessThan(tip.x, underarm.x - 0.03 * box.width)
        // Probes either side of the shoulder line (neck -> break -> tip).
        let mid1 = CGPoint(x: (neck.x + brk.x) / 2, y: (neck.y + brk.y) / 2)
        let mid2 = CGPoint(x: (brk.x + tip.x) / 2, y: (brk.y + tip.y) / 2)
        for m in [mid1, mid2] {
            XCTAssertTrue(path.contains(CGPoint(x: m.x, y: m.y + 8)), "below shoulder line \(m)")
            XCTAssertFalse(path.contains(CGPoint(x: m.x, y: m.y - 8)), "above shoulder line \(m)")
        }
        // The region beyond the neck at the seam's height is shirt, and it is outboard of the body edge.
        XCTAssertTrue(path.contains(CGPoint(x: (tip.x + underarm.x) / 2, y: tip.y + 20)))
        // Widest point across the sleeves is wider than the body at the underarm.
        let widest = path.boundingRect.width
        XCTAssertGreaterThan(widest, 2 * sil.body.underarmHalfWidth * box.width + 0.1 * box.width)
        // A body of this width at underarm level, not the arm, is what the probe just outside it hits:
        // between cuff and body the sleeve is solid at mid sleeve height.
        let midY = (tip.y + underarm.y) / 2
        XCTAssertTrue(path.contains(CGPoint(x: underarm.x - 25, y: midY)))
        XCTAssertTrue(path.contains(CGPoint(x: box.width - underarm.x + 25, y: midY)))
    }

    // MARK: Sleeve print (front/back)

    func testSleeveFrameInsideSleeveAfterForeshorteningAndTilt() throws {
        let underarm = px(CGPoint(x: 0.5 - sil.body.underarmHalfWidth, y: sil.body.underarmY))
        let underarmR = CGPoint(x: box.width - underarm.x, y: underarm.y)
        // Silhouette outline polygon points for edge distances: use the path itself by sampling.
        for (name, path) in [("front", front()), ("back", back())] {
            for slot in [SleeveSlot.viewerLeft, .viewerRight] {
                let corners = sleeveCorners(slot: slot)
                for c in corners {
                    XCTAssertTrue(path.contains(c), "\(name) \(slot) corner \(c) outside")
                    // At least 4 px clearance from the outline: the 4 compass points at 4 px are all inside.
                    for (dx, dy) in [(4.0, 0.0), (-4, 0), (0, 4), (0, -4)] {
                        XCTAssertTrue(path.contains(CGPoint(x: c.x + dx, y: c.y + dy)), "\(name) \(slot) corner \(c) within 4px of edge")
                    }
                }
                // The underarm notch vertex must not sit inside the print frame.
                let notch = slot == .viewerLeft ? underarm : underarmR
                XCTAssertFalse(polygonContains(corners, notch), "\(name) \(slot) frame covers the underarm")
                // And the frame keeps its distance from it.
                XCTAssertGreaterThan(distanceToEdges(notch, corners), 4)
            }
        }
    }

    /// The tilt sign matters: the print's top edge leans toward the shoulder (toward the body
    /// centre) on both sleeves, and the sign-flipped transform leaves the frame outside the
    /// outline (so the clearance test above really discriminates).
    func testSleeveTiltSign() {
        for slot in [SleeveSlot.viewerLeft, .viewerRight] {
            let f = ShirtTemplate.sleeveFrame(for: .leftSleeve, slot: slot, in: box, style: style)
            let corners = sleeveCorners(slot: slot)   // order: TL, TR, BR, BL
            let towardBody: CGFloat = slot == .viewerLeft ? 1 : -1
            // Frame top-centre ends up displaced toward the body centre, bottom-centre away from it.
            let top = (corners[0].x + corners[1].x) / 2 - f.midX
            let bottom = (corners[2].x + corners[3].x) / 2 - f.midX
            XCTAssertGreaterThan(top * towardBody, 10, "\(slot) top should lean toward the body")
            XCTAssertLessThan(bottom * towardBody, -10, "\(slot) bottom should lean away from the body")
            // Flipped sign: rotate by the negated angle and require something to go wrong.
            let theta = -ShirtTemplate.sleeveRotation(slot: slot, style: style) * .pi / 180
            let flipped = [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)].map { sx, sy -> CGPoint in
                let x = CGFloat(sx) * f.width / 2 * ShirtTemplate.sleeveForeshortening
                let y = CGFloat(sy) * f.height / 2
                return CGPoint(x: f.midX + x * cos(theta) - y * sin(theta), y: f.midY + x * sin(theta) + y * cos(theta))
            }
            let path = front()
            let flippedOutside = flipped.contains { c in
                [(4.0, 0.0), (-4, 0), (0, 4), (0, -4), (0, 0)].contains { !path.contains(CGPoint(x: c.x + $0.0, y: c.y + $0.1)) }
            }
            XCTAssertTrue(flippedOutside, "\(slot): a wrong tilt sign would still pass the containment test")
        }
    }

    func testSleeveFrameStaysInsideSleeveTubeNotBody() throws {
        // Every corner is outboard of the shoulder seam line (tip -> underarm) or at least
        // not past the body centre-line of the sleeve opening: the print belongs to the sleeve.
        let tip = px(sil.shoulderTip)
        let underarm = px(CGPoint(x: 0.5 - sil.body.underarmHalfWidth, y: sil.body.underarmY))
        for c in sleeveCorners(slot: .viewerLeft) {
            // Seam line x at the corner's y (clamped to the opening).
            let t = max(0, min(1, (c.y - tip.y) / (underarm.y - tip.y)))
            let seamX = tip.x + t * (underarm.x - tip.x)
            XCTAssertLessThan(c.x, seamX + 0.03 * box.width, "corner \(c) strays into the body")
        }
    }

    /// Re-derives the tilt from the silhouette points: the sleeve axis runs from the middle of the
    /// armhole opening (tip to underarm) to the middle of the cuff; the print's "up" follows it
    /// toward the shoulder.
    func testTiltMatchesSleeveDirection() throws {
        guard case let .set(cuffOuter, cuffInner) = sil.sleeve else { return XCTFail("not a set-in sleeve") }
        let tip = px(sil.shoulderTip)
        let underarm = px(CGPoint(x: 0.5 - sil.body.underarmHalfWidth, y: sil.body.underarmY))
        let co = px(cuffOuter), ci = px(cuffInner)
        let shoulderEnd = CGPoint(x: (tip.x + underarm.x) / 2, y: (tip.y + underarm.y) / 2)
        let cuff = CGPoint(x: (co.x + ci.x) / 2, y: (co.y + ci.y) / 2)
        let up = CGPoint(x: shoulderEnd.x - cuff.x, y: shoulderEnd.y - cuff.y)
        // Clockwise rotation (screen coordinates) turning (0,-1) onto `up`.
        let derived = atan2(up.x, -up.y) * 180 / .pi
        XCTAssertEqual(spec.sleeveTiltDegrees, derived, accuracy: 3)
        XCTAssertGreaterThan(ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: style), 0)
        XCTAssertEqual(ShirtTemplate.sleeveRotation(slot: .viewerRight, style: style),
                       -ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: style))
        // The edge directions of the sleeve (outer: tip -> cuffOuter) bracket the tilt.
        let outer = CGPoint(x: tip.x - co.x, y: tip.y - co.y)
        let inner = CGPoint(x: underarm.x - ci.x, y: underarm.y - ci.y)
        let outerDeg = atan2(outer.x, -outer.y) * 180 / .pi
        let innerDeg = atan2(inner.x, -inner.y) * 180 / .pi
        XCTAssertGreaterThanOrEqual(spec.sleeveTiltDegrees, min(outerDeg, innerDeg) - 1)
        XCTAssertLessThanOrEqual(spec.sleeveTiltDegrees, max(outerDeg, innerDeg) + 1)
    }

    // MARK: Side view

    func testSideTrapezoidAndPrint() throws {
        let side = spec.side
        let sleeve = try XCTUnwrap(side.sleeve)
        let trap = [CGPoint(x: 0.5 - sleeve.topHalfWidth, y: sleeve.topY),
                    CGPoint(x: 0.5 + sleeve.topHalfWidth, y: sleeve.topY),
                    CGPoint(x: 0.5 + sleeve.bottomHalfWidth, y: sleeve.bottomY),
                    CGPoint(x: 0.5 - sleeve.bottomHalfWidth, y: sleeve.bottomY)].map(px)
        let f = ShirtTemplate.sideSleeveFrame(for: .leftSleeve, in: box, style: style)
        XCTAssertEqual(f.width / f.height, spec.sleevePrintSize.width / spec.sleevePrintSize.height, accuracy: 1e-6)
        let corners = [CGPoint(x: f.minX, y: f.minY), CGPoint(x: f.maxX, y: f.minY),
                       CGPoint(x: f.maxX, y: f.maxY), CGPoint(x: f.minX, y: f.maxY)]
        for c in corners {
            XCTAssertTrue(polygonContains(trap, c), "side print corner \(c)")
            XCTAssertGreaterThan(distanceToEdges(c, trap), 4, "side print corner \(c) hugs the trapezoid edge")
        }
        // Trapezoid between the two wrap strips.
        let strip = ShirtTemplate.sideStripWidth(in: box, style: style)
        let leftStripEnd = ShirtTemplate.sideStripX(onViewerLeft: true, in: box, style: style) + strip
        let rightStripStart = ShirtTemplate.sideStripX(onViewerLeft: false, in: box, style: style)
        XCTAssertGreaterThan(trap.map(\.x).min()!, leftStripEnd)
        XCTAssertLessThan(trap.map(\.x).max()!, rightStripStart)
        // Strips sit on the torso edges and the torso is wider than classic's.
        XCTAssertEqual(ShirtTemplate.sideStripX(onViewerLeft: true, in: box, style: style), side.torsoLeftX * box.width, accuracy: 0.001)
        XCTAssertEqual(rightStripStart + strip, side.torsoRightX * box.width, accuracy: 0.001)
        let classic = ShirtStyle.classic.spec.side
        XCTAssertGreaterThan(side.torsoRightX - side.torsoLeftX, classic.torsoRightX - classic.torsoLeftX + 0.04)
        // Sleeve hangs inside the torso vertically.
        XCTAssertGreaterThanOrEqual(sleeve.topY, side.neckY)
        XCTAssertLessThan(sleeve.bottomY, side.hemY)
    }

    // MARK: Snapshots

    private func sampleDesign(withLayers: Bool) -> Design {
        var d = Design(name: "Oversized", shirtColor: RGBAColor(red: 0.2, green: 0.45, blue: 0.75), style: style)
        guard withLayers else { return d }
        var body = Layer(content: .text(TextSpec(string: "MM", color: .black)))
        body.transform.scale = 0.9
        d.add(body, to: .front)
        d.add(body, to: .back)
        var sleeve = Layer(content: .text(TextSpec(string: "MM", color: .black)))
        sleeve.transform.scale = 2
        d.add(sleeve, to: .leftSleeve)
        d.add(sleeve, to: .rightSleeve)
        return d
    }

    private struct Pixels {
        let width: Int, height: Int
        let data: [UInt8]   // RGBA premultiplied
        func rgba(_ x: Int, _ y: Int) -> (r: Double, g: Double, b: Double, a: UInt8) /* un-premultiplied, 0...1 */ {
            let i = (y * width + x) * 4
            let a = data[i + 3]
            guard a > 0 else { return (0, 0, 0, 0) }
            return (Double(data[i]) / Double(a), Double(data[i + 1]) / Double(a), Double(data[i + 2]) / Double(a), a)
        }
    }

    private func decode(_ data: Data) throws -> Pixels {
        let src = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let cg = try XCTUnwrap(CGImageSourceCreateImageAtIndex(src, 0, nil))
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        let ctx = try XCTUnwrap(CGContext(data: &bytes, width: cg.width, height: cg.height, bitsPerComponent: 8,
                                          bytesPerRow: cg.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return Pixels(width: cg.width, height: cg.height, data: bytes)
    }

    /// Number of fully opaque pixels in `r` whose (un-premultiplied) colour is far from the shirt colour.
    private func differing(_ px: Pixels, in r: CGRect, from shirt: RGBAColor) -> Int {
        var n = 0
        for y in Int(r.minY)..<Int(r.maxY) {
            for x in Int(r.minX)..<Int(r.maxX) {
                let p = px.rgba(x, y)
                guard p.a == 255 else { continue }
                let d = abs(p.r - shirt.red) + abs(p.g - shirt.green) + abs(p.b - shirt.blue)
                if d > 0.3 { n += 1 }
            }
        }
        return n
    }

    func testMockupSnapshotsAndPrintsAreVisible() throws {
        let width: CGFloat = 1000
        let layered = sampleDesign(withLayers: true)
        let bare = sampleDesign(withLayers: false)
        let shirt = layered.shirtColor
        for side in ShirtSide.allCases {
            let name = "oversized-\(side.rawValue)"
            let data = try XCTUnwrap(Exporter.mockupPNG(design: layered, side: side, width: width), name)
            let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            attachment.name = name
            attachment.lifetime = .keepAlways
            add(attachment)

            let img = try decode(data)
            XCTAssertEqual(img.width, 1000, name)
            XCTAssertEqual(img.height, Int(width * spec.aspectHeightOverWidth), name)
            // Shirt centre is opaque; the corner outside the shirt is transparent.
            XCTAssertEqual(img.rgba(500, img.height / 2).a, 255, "\(name) centre top")
            XCTAssertEqual(img.rgba(2, 2).a, 0, "\(name) corner")

            let bareImg = try decode(try XCTUnwrap(Exporter.mockupPNG(design: bare, side: side, width: width)))
            // The plain shirt is the shirt colour at the centre (opaque, un-premultiplied).
            let c = bareImg.rgba(500, img.height * 3 / 4)
            XCTAssertEqual(c.a, 255)
            XCTAssertEqual(c.r, shirt.red, accuracy: 0.02)
            XCTAssertEqual(c.g, shirt.green, accuracy: 0.02)
            XCTAssertEqual(c.b, shirt.blue, accuracy: 0.02)

            var rects: [(String, CGRect)] = []
            if side == .front || side == .back {
                let area: Area = side == .front ? .front : .back
                let f = ShirtTemplate.frame(for: area, in: box, style: style)
                rects.append(("body", f.insetBy(dx: f.width * 0.25, dy: f.height * 0.25)))
                for area in [Area.leftSleeve, .rightSleeve] {
                    let slot = try XCTUnwrap(ShirtTemplate.slot(for: area, side: side))
                    // Core rect: 30x30 px about the centre of the transformed strip (rotation about
                    // the centre leaves the centre fixed).
                    let sf = ShirtTemplate.sleeveFrame(for: area, slot: slot, in: box, style: style)
                    rects.append(("sleeve-\(slot)", CGRect(x: sf.midX - 20, y: sf.midY - 20, width: 40, height: 40)))
                }
            } else {
                let sleeveArea: Area = side == .left ? .leftSleeve : .rightSleeve
                let sf = ShirtTemplate.sideSleeveFrame(for: sleeveArea, in: box, style: style)
                rects.append(("side-sleeve", sf.insetBy(dx: sf.width * 0.3, dy: sf.height * 0.3)))
                // Wrap strips on the torso edges.
                let strip = ShirtTemplate.sideStripWidth(in: box, style: style)
                let y = 0.35 * box.height
                for onLeft in [true, false] {
                    let x = ShirtTemplate.sideStripX(onViewerLeft: onLeft, in: box, style: style)
                    rects.append(("strip-\(onLeft)", CGRect(x: x, y: y, width: strip, height: 0.2 * box.height)))
                }
            }
            for (label, r) in rects {
                let with = differing(img, in: r, from: shirt)
                let without = differing(bareImg, in: r, from: shirt)
                XCTAssertEqual(without, 0, "\(name) \(label): control shows print")
                if label.hasPrefix("strip") { continue }   // strips show part of the body print; checked below
                XCTAssertGreaterThan(with, 20, "\(name) \(label): print not visible")
            }
            if side == .left || side == .right {
                let total = rects.filter { $0.0.hasPrefix("strip") }.map { differing(img, in: $0.1, from: shirt) }.reduce(0, +)
                XCTAssertGreaterThan(total, 0, "\(name): no wrap strip print")
            }
        }
    }
}
