import XCTest
import SwiftUI
@testable import Shirty

@MainActor
final class VNeckStyleTests: XCTestCase {
    private let box = CGSize(width: 1000, height: 1100)
    private var rect: CGRect { CGRect(origin: .zero, size: box) }
    private let depth: CGFloat = 0.20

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
        XCTAssertGreaterThan(frame.minY, depth * box.height + 0.02 * box.height)
    }

    func testBodyPrintsInsideSilhouette() {
        for (area, side) in [(Area.front, ShirtSide.front), (.back, .back)] {
            let frame = ShirtTemplate.frame(for: area, in: box, style: .vneck)
            let p = path(side)
            XCTAssertTrue(rect.contains(frame))
            XCTAssertTrue(p.boundingRect.contains(frame))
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
        for area in [Area.leftSleeve, .rightSleeve] {
            for (slot, side) in [(SleeveSlot.viewerLeft, ShirtSide.front), (.viewerRight, .front),
                                 (.viewerLeft, .back), (.viewerRight, .back)] {
                let f = ShirtTemplate.sleeveFrame(for: area, slot: slot, in: box, style: .vneck)
                XCTAssertTrue(path(side).contains(CGPoint(x: f.midX, y: f.midY)), "\(area) \(slot)")
            }
        }
    }

    func testPrintAspectMatchesPrintSize() {
        let s = ShirtStyle.vneck.spec
        let f = ShirtTemplate.frame(for: .front, in: box, style: .vneck)
        XCTAssertEqual(f.width / f.height, s.bodyPrintSize.width / s.bodyPrintSize.height, accuracy: 0.001)
        let sl = ShirtTemplate.frame(for: .leftSleeve, in: box, style: .vneck)
        XCTAssertEqual(sl.width / sl.height, s.sleevePrintSize.width / s.sleevePrintSize.height, accuracy: 0.001)
        XCTAssertEqual(s.sleeveTiltDegrees, 47)
        XCTAssertFalse(s.showsInPicker)
    }

    func testSnapshotsAllSides() throws {
        var design = Design(name: "V", shirtColor: RGBAColor(red: 0.85, green: 0.9, blue: 0.95), style: .vneck)
        for area in Area.allCases {
            design.layers[area] = [Layer(content: .text(TextSpec(string: area.title)))]
        }
        for side in ShirtSide.allCases {
            let data = try XCTUnwrap(Exporter.mockupPNG(design: design, side: side, width: 800))
            let a = XCTAttachment(data: data, uniformTypeIdentifier: "public.png")
            a.name = "vneck-\(side.rawValue)"
            a.lifetime = .keepAlways
            add(a)
        }
    }
}
