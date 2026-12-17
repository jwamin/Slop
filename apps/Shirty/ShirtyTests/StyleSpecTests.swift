import XCTest
import SwiftUI
@testable import Shirty

/// Golden values captured from the pre-refactor code (classic and babydoll).
enum GoldenStyle {
    static func pathString(_ style: ShirtStyle, _ side: ShirtSide) -> String {
        let p = ShirtShape(style: style, side: side).path(in: CGRect(x: 0, y: 0, width: 1000, height: 1100))
        var out: [String] = []
        p.forEach { e in
            func f(_ v: CGPoint) -> String { String(format: "%.2f,%.2f", v.x, v.y) }
            switch e {
            case .move(let a): out.append("M" + f(a))
            case .line(let a): out.append("L" + f(a))
            case .quadCurve(let a, let c): out.append("Q" + f(c) + ">" + f(a))
            case .curve(let a, let c1, let c2): out.append("C" + f(c1) + ">" + f(c2) + ">" + f(a))
            case .closeSubpath: out.append("Z")
            }
        }
        return out.joined(separator: " ")
    }

    static func rectString(_ r: CGRect) -> String {
        String(format: "%.3f,%.3f,%.3f,%.3f", r.minX, r.minY, r.width, r.height)
    }

    static func numbers(_ style: ShirtStyle) -> String {
        let box = CGSize(width: 1000, height: 1100)
        var parts: [String] = []
        parts.append("aspect=\(ShirtTemplate.aspectHeightOverWidth(for: style))")
        for area in Area.allCases {
            let s = ShirtTemplate.printSize(for: area, style: style)
            parts.append("\(area.rawValue) print=\(Int(s.width))x\(Int(s.height)) frame=\(rectString(ShirtTemplate.frame(for: area, in: box, style: style)))")
        }
        for area in [Area.leftSleeve, .rightSleeve] {
            for slot in [SleeveSlot.viewerLeft, .viewerRight] {
                parts.append("\(area.rawValue) slot=\(slot) sleeveFrame=\(rectString(ShirtTemplate.sleeveFrame(for: area, slot: slot, in: box, style: style))) rot=\(ShirtTemplate.sleeveRotation(slot: slot, style: style))")
            }
            parts.append("\(area.rawValue) side=\(rectString(ShirtTemplate.sideSleeveFrame(for: area, in: box, style: style)))")
        }
        return parts.joined(separator: "\n")
    }
}

final class StyleSpecTests: XCTestCase {
    static let goldenPaths: [String: String] = [
        "classic|front": "M380.00,33.00 L220.00,77.00 L20.00,264.00 L110.00,385.00 L220.00,308.00 L220.00,1067.00 L780.00,1067.00 L780.00,308.00 L890.00,385.00 L980.00,264.00 L780.00,77.00 L620.00,33.00 Q500.00,165.00>380.00,33.00 Z",
        "classic|back": "M380.00,33.00 L220.00,77.00 L20.00,264.00 L110.00,385.00 L220.00,308.00 L220.00,1067.00 L780.00,1067.00 L780.00,308.00 L890.00,385.00 L980.00,264.00 L780.00,77.00 L620.00,33.00 Q500.00,165.00>380.00,33.00 Z",
        "classic|left": "M400.00,44.00 L600.00,44.00 L690.00,110.00 L690.00,1067.00 L310.00,1067.00 L310.00,110.00 Z M370.00,77.00 L630.00,77.00 L600.00,363.00 L400.00,363.00 Z",
        "classic|right": "M400.00,44.00 L600.00,44.00 L690.00,110.00 L690.00,1067.00 L310.00,1067.00 L310.00,110.00 Z M370.00,77.00 L630.00,77.00 L600.00,363.00 L400.00,363.00 Z",
        "babydoll|front": "M380.00,44.00 L250.00,88.00 L80.00,220.00 L130.00,330.00 L250.00,297.00 Q310.00,638.00>240.00,1034.00 L760.00,1034.00 Q690.00,638.00>750.00,297.00 L870.00,330.00 L920.00,220.00 L750.00,88.00 L620.00,44.00 Q500.00,220.00>380.00,44.00 Z",
        "babydoll|back": "M380.00,44.00 L250.00,88.00 L80.00,220.00 L130.00,330.00 L250.00,297.00 Q310.00,638.00>240.00,1034.00 L760.00,1034.00 Q690.00,638.00>750.00,297.00 L870.00,330.00 L920.00,220.00 L750.00,88.00 L620.00,44.00 Q500.00,220.00>380.00,44.00 Z",
        "babydoll|left": "M400.00,44.00 L600.00,44.00 L690.00,110.00 L690.00,1034.00 L310.00,1034.00 L310.00,110.00 Z M370.00,77.00 L630.00,77.00 L600.00,363.00 L400.00,363.00 Z",
        "babydoll|right": "M400.00,44.00 L600.00,44.00 L690.00,110.00 L690.00,1034.00 L310.00,1034.00 L310.00,110.00 Z M370.00,77.00 L630.00,77.00 L600.00,363.00 L400.00,363.00 Z",
    ]

    static let goldenNumbers: [String: String] = [
        "classic": """
        aspect=1.1
        front print=4500x5400 frame=300.000,187.000,400.000,480.000
        back print=4500x5400 frame=300.000,187.000,400.000,480.000
        leftSleeve print=1200x1200 frame=50.000,165.000,120.000,120.000
        rightSleeve print=1200x1200 frame=830.000,165.000,120.000,120.000
        leftSleeve slot=viewerLeft sleeveFrame=90.000,192.500,120.000,120.000 rot=47.0
        leftSleeve slot=viewerRight sleeveFrame=790.000,192.500,120.000,120.000 rot=-47.0
        leftSleeve side=415.000,132.000,170.000,170.000
        rightSleeve slot=viewerLeft sleeveFrame=90.000,192.500,120.000,120.000 rot=47.0
        rightSleeve slot=viewerRight sleeveFrame=790.000,192.500,120.000,120.000 rot=-47.0
        rightSleeve side=415.000,132.000,170.000,170.000
        """,
        "babydoll": """
        aspect=1.0
        front print=3600x4200 frame=310.000,198.000,380.000,443.333
        back print=3600x4200 frame=310.000,198.000,380.000,443.333
        leftSleeve print=900x900 frame=80.000,154.000,100.000,100.000
        rightSleeve print=900x900 frame=820.000,154.000,100.000,100.000
        leftSleeve slot=viewerLeft sleeveFrame=130.000,170.500,100.000,100.000 rot=55.0
        leftSleeve slot=viewerRight sleeveFrame=770.000,170.500,100.000,100.000 rot=-55.0
        leftSleeve side=415.000,132.000,170.000,170.000
        rightSleeve slot=viewerLeft sleeveFrame=130.000,170.500,100.000,100.000 rot=55.0
        rightSleeve slot=viewerRight sleeveFrame=770.000,170.500,100.000,100.000 rot=-55.0
        rightSleeve side=415.000,132.000,170.000,170.000
        """,
    ]

    func testClassicAndBabydollOutputIsUnchanged() {
        for style in [ShirtStyle.classic, .babydoll] {
            for side in ShirtSide.allCases {
                XCTAssertEqual(GoldenStyle.pathString(style, side), Self.goldenPaths["\(style.rawValue)|\(side.rawValue)"],
                               "\(style) \(side) path changed")
            }
            XCTAssertEqual(GoldenStyle.numbers(style), Self.goldenNumbers[style.rawValue], "\(style) numbers changed")
        }
    }

    // MARK: Decoding

    func testUnknownStyleDecodesAsClassicAndKeepsLayers() throws {
        var design = Design(name: "Future", style: .babydoll)
        design.add(Layer(content: .text(TextSpec(string: "Hi"))), to: .front)
        var json = try XCTUnwrap(String(data: JSONEncoder().encode(design), encoding: .utf8))
        json = json.replacingOccurrences(of: "\"babydoll\"", with: "\"hoodie2030\"")
        let decoded = try JSONDecoder().decode(Design.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.style, .classic)
        XCTAssertEqual(decoded.name, "Future")
        XCTAssertEqual(decoded.layers(in: .front).count, 1)
    }

    func testEveryStyleRoundTripsAndHasTitle() throws {
        XCTAssertEqual(ShirtStyle.allCases.map(\.rawValue),
                       ["classic", "babydoll", "vneck", "raglan", "longSleeve", "tank", "oversized"])
        for style in ShirtStyle.allCases {
            let data = try JSONEncoder().encode(Design(style: style))
            XCTAssertEqual(try JSONDecoder().decode(Design.self, from: data).style, style)
            XCTAssertFalse(style.title.isEmpty)
        }
        XCTAssertEqual(ShirtStyle.vneck.title, "V-Neck")
        XCTAssertEqual(ShirtStyle.longSleeve.title, "Long Sleeve")
    }

    // MARK: Geometry for every style

    func testEveryStyleGeometryIsConsistent() {
        for style in ShirtStyle.allCases {
            let spec = style.spec
            let box = CGSize(width: 1000, height: 1000 * spec.aspectHeightOverWidth)
            let bounds = CGRect(origin: .zero, size: box)
            let rect = CGRect(origin: .zero, size: box)
            let front = ShirtShape(style: style, side: .front).path(in: rect)
            let back = ShirtShape(style: style, side: .back).path(in: rect)
            XCTAssertEqual(ShirtTemplate.areas(for: style).contains(.front), true)
            for area in ShirtTemplate.areas(for: style) {
                let f = ShirtTemplate.frame(for: area, in: box, style: style)
                XCTAssertTrue(bounds.contains(f), "\(style) \(area) outside box")
                let size = ShirtTemplate.printSize(for: area, style: style)
                XCTAssertEqual(f.width / f.height, size.width / size.height, accuracy: 0.001)
                switch area {
                case .front: XCTAssertTrue(front.contains(CGPoint(x: f.midX, y: f.midY)), "\(style) front centre")
                case .back: XCTAssertTrue(back.contains(CGPoint(x: f.midX, y: f.midY)), "\(style) back centre")
                case .leftSleeve, .rightSleeve:
                    for slot in [SleeveSlot.viewerLeft, .viewerRight] {
                        let sf = ShirtTemplate.sleeveFrame(for: area, slot: slot, in: box, style: style)
                        XCTAssertTrue(bounds.contains(sf), "\(style) sleeve frame outside box")
                        XCTAssertTrue(front.contains(CGPoint(x: sf.midX, y: sf.midY)), "\(style) \(slot) sleeve centre")
                    }
                }
            }
            XCTAssertEqual(ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: style),
                           -ShirtTemplate.sleeveRotation(slot: .viewerRight, style: style))
            XCTAssertEqual(ShirtTemplate.sleeveRotation(slot: .viewerLeft, style: style), spec.sleeveTiltDegrees)
        }
    }

    func testRightSleeveIsMirroredFromLeft() {
        let box = CGSize(width: 1000, height: 1100)
        for style in ShirtStyle.allCases {
            let l = ShirtTemplate.frame(for: .leftSleeve, in: box, style: style)
            let r = ShirtTemplate.frame(for: .rightSleeve, in: box, style: style)
            XCTAssertEqual(l.minX, box.width - r.maxX, accuracy: 0.001)
            XCTAssertEqual(l.minY, r.minY, accuracy: 0.001)
        }
    }

    func testPickerVisibilityAndNewStyleSpecs() {
        XCTAssertTrue(ShirtStyle.classic.spec.showsInPicker)
        XCTAssertTrue(ShirtStyle.babydoll.spec.showsInPicker)
        for style in [ShirtStyle.vneck, .raglan, .longSleeve, .tank, .oversized] {
            XCTAssertFalse(style.spec.showsInPicker)
        }
        XCTAssertEqual(ShirtStyle.raglan.spec.silhouette.seams, [.raglan])
        XCTAssertFalse(ShirtSeamsShape(style: .raglan, side: .front).path(in: CGRect(x: 0, y: 0, width: 100, height: 110)).isEmpty)
        XCTAssertTrue(ShirtSeamsShape(style: .raglan, side: .left).path(in: CGRect(x: 0, y: 0, width: 100, height: 110)).isEmpty)
        XCTAssertTrue(ShirtSeamsShape(style: .classic, side: .front).path(in: CGRect(x: 0, y: 0, width: 100, height: 110)).isEmpty)
    }

    // MARK: Builder options

    private func hand(neck: Neckline = .crew, sleeve: SleeveKind) -> SilhouetteSpec {
        SilhouetteSpec(frontNeckline: neck, neckY: 0.03, neckHalfWidth: 0.12,
                       shoulderTip: CGPoint(x: 0.22, y: 0.07), sleeve: sleeve,
                       body: BodySpec(underarmY: 0.28, underarmHalfWidth: 0.28, hemY: 0.97, hemHalfWidth: 0.28))
    }

    private let unit = CGRect(x: 0, y: 0, width: 1, height: 1)

    func testVNecklineCutsToDepthAndBackIsCrew() {
        let spec = hand(neck: .v(depth: 0.30), sleeve: .set(cuffOuter: CGPoint(x: 0.02, y: 0.24), cuffInner: CGPoint(x: 0.11, y: 0.35)))
        let front = SilhouetteBuilder.frontBackPath(spec, isBack: false, in: unit)
        let back = SilhouetteBuilder.frontBackPath(spec, isBack: true, in: unit)
        XCTAssertFalse(front.contains(CGPoint(x: 0.5, y: 0.30 - 0.01)))
        XCTAssertTrue(front.contains(CGPoint(x: 0.5, y: 0.30 + 0.01)))
        XCTAssertTrue(back.contains(CGPoint(x: 0.5, y: 0.30 - 0.01)))   // back is a crew
    }

    func testNoSleeveOmitsArmAndLongSleeveReachesCuff() {
        let short = hand(sleeve: .set(cuffOuter: CGPoint(x: 0.02, y: 0.24), cuffInner: CGPoint(x: 0.11, y: 0.35)))
        let none = hand(sleeve: .none(armholeDepth: 0.24))
        let long = hand(sleeve: .set(cuffOuter: CGPoint(x: 0.02, y: 0.80), cuffInner: CGPoint(x: 0.14, y: 0.80)))
        let sleevePoint = CGPoint(x: 0.12, y: 0.25)
        XCTAssertTrue(SilhouetteBuilder.frontBackPath(short, isBack: false, in: unit).contains(sleevePoint))
        XCTAssertFalse(SilhouetteBuilder.frontBackPath(none, isBack: false, in: unit).contains(sleevePoint))
        let nearCuff = CGPoint(x: 0.09, y: 0.76)
        XCTAssertTrue(SilhouetteBuilder.frontBackPath(long, isBack: false, in: unit).contains(nearCuff))
        XCTAssertFalse(SilhouetteBuilder.frontBackPath(short, isBack: false, in: unit).contains(nearCuff))
    }

    // MARK: Tank availability and export

    func testTankAreas() {
        XCTAssertEqual(ShirtTemplate.areas(for: .tank), [.front, .back])
        XCTAssertEqual(ShirtTemplate.areas(for: .classic), Area.allCases)
        XCTAssertFalse(ShirtTemplate.isAvailable(.leftSleeve, style: .tank))
        XCTAssertTrue(ShirtTemplate.isAvailable(.back, style: .tank))
    }

    @MainActor
    func testTankExportSkipsSleeves() throws {
        var design = Design(name: "T", style: .tank)
        for area in Area.allCases { design.add(Layer(content: .text(TextSpec(string: "x"))), to: area) }
        XCTAssertNil(Exporter.areaPNG(design: design, area: .leftSleeve))
        XCTAssertNotNil(Exporter.areaPNG(design: design, area: .front))
        let urls = try Exporter.exportAll(design: design)
        XCTAssertEqual(urls.map(\.lastPathComponent).sorted(),
                       ["T-mockup-back.png", "T-mockup-front.png", "T-mockup-left.png", "T-mockup-right.png",
                        "T-print-back.png", "T-print-front.png"])
        // Sleeve layers are kept, just hidden.
        XCTAssertEqual(design.layers(in: .leftSleeve).count, 1)
    }

    func testExplicitBackNecklineIsHonoured() {
        var spec = hand(neck: .v(depth: 0.30), sleeve: .set(cuffOuter: CGPoint(x: 0.02, y: 0.24), cuffInner: CGPoint(x: 0.11, y: 0.35)))
        let probe = CGPoint(x: 0.5, y: 0.30 - 0.01)
        // nil: V front gives a crew back.
        XCTAssertTrue(SilhouetteBuilder.frontBackPath(spec, isBack: true, in: unit).contains(probe))
        // Explicit V back is kept.
        spec.backNeckline = .v(depth: 0.30)
        XCTAssertFalse(SilhouetteBuilder.frontBackPath(spec, isBack: true, in: unit).contains(probe))
    }

    func testArmholeDepthWinsOverUnderarmYForSleeveless() {
        var spec = hand(sleeve: .none(armholeDepth: 0.24))
        let base = SilhouetteBuilder.frontBackPath(spec, isBack: false, in: unit)
        spec.body.underarmY = 0.45
        XCTAssertEqual(SilhouetteBuilder.frontBackPath(spec, isBack: false, in: unit), base)
        spec.sleeve = .none(armholeDepth: 0.40)
        XCTAssertNotEqual(SilhouetteBuilder.frontBackPath(spec, isBack: false, in: unit), base)
    }

    func testSideStripNumbersLiveInTheSpec() {
        for style in ShirtStyle.allCases {
            XCTAssertEqual(ShirtTemplate.sideStripWidth(in: CGSize(width: 1000, height: 1100), style: style), 90, accuracy: 0.001)
            XCTAssertEqual(ShirtTemplate.sideStripFraction(style: style), 0.6, accuracy: 0.0001)
        }
    }
}
