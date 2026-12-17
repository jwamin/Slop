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
}
