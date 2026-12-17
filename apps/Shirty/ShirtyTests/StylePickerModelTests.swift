import XCTest
@testable import Shirty

final class StylePickerModelTests: XCTestCase {
    func testFallbackArea() {
        XCTAssertEqual(StylePickerModel.fallbackArea(current: .leftSleeve, style: .tank), .front)
        XCTAssertEqual(StylePickerModel.fallbackArea(current: .leftSleeve, style: .classic), .leftSleeve)
    }

    func testFallbackAreaKeepsAvailableAreas() {
        XCTAssertEqual(StylePickerModel.fallbackArea(current: .back, style: .tank), .back)
        XCTAssertEqual(StylePickerModel.fallbackArea(current: .front, style: .tank), .front)
    }

    func testVisibleStylesKeepsHiddenCurrentInPlace() {
        let all: [ShirtStyle] = [.classic, .vneck, .babydoll, .tank]
        let result = StylePickerModel.visibleStyles(current: .vneck, all: all) { $0 != .vneck && $0 != .tank }
        XCTAssertEqual(result, [.classic, .vneck, .babydoll])
    }

    func testAvailableAreas() {
        XCTAssertEqual(Set(StylePickerModel.availableAreas(for: .classic)), Set(Area.allCases))
        XCTAssertEqual(StylePickerModel.availableAreas(for: .tank), [.front, .back])
    }

    func testVisibleStyles() {
        let visible = StylePickerModel.visibleStyles(current: .classic)
        XCTAssertEqual(visible, ShirtStyle.allCases.filter { $0.spec.showsInPicker })
        // Hidden-current behaviour, with a fake hidden style (all styles are visible for real).
        let hideTank: (ShirtStyle) -> Bool = { $0 != .tank }
        let withHidden = StylePickerModel.visibleStyles(current: .tank, isVisible: hideTank)
        XCTAssertEqual(withHidden, ShirtStyle.allCases)
        let withoutHidden = StylePickerModel.visibleStyles(current: .classic, isVisible: hideTank)
        XCTAssertFalse(withoutHidden.contains(.tank))
        XCTAssertEqual(withoutHidden, ShirtStyle.allCases.filter { $0 != .tank })
    }

    func testHiddenAreaNotice() {
        var design = Design()
        design.style = .classic
        design.add(Layer(content: .text(TextSpec(string: "x"))), to: .leftSleeve)
        XCTAssertNil(StylePickerModel.hiddenAreaNotice(design: design))
        design.style = .tank
        let notice = StylePickerModel.hiddenAreaNotice(design: design)
        XCTAssertNotNil(notice)
        XCTAssertTrue(notice?.contains("Tank") == true)
        XCTAssertTrue(notice?.contains("Left Sleeve") == true)
        var empty = Design()
        empty.style = .tank
        XCTAssertNil(StylePickerModel.hiddenAreaNotice(design: empty))
    }
}
