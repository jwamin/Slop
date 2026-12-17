import Foundation

/// Pure logic behind the editor's style and area pickers.
enum StylePickerModel {
    /// Styles shown in the style picker, in `allCases` order. The current style is always
    /// included so the picker has a valid selection.
    static func visibleStyles(
        current: ShirtStyle,
        all: [ShirtStyle] = ShirtStyle.allCases,
        isVisible: (ShirtStyle) -> Bool = { $0.spec.showsInPicker }
    ) -> [ShirtStyle] {
        all.filter { isVisible($0) || $0 == current }
    }

    static func availableAreas(for style: ShirtStyle) -> [Area] {
        ShirtTemplate.areas(for: style)
    }

    /// The area to show after a style change: the current one if still available, else front.
    static func fallbackArea(current: Area, style: ShirtStyle) -> Area {
        ShirtTemplate.isAvailable(current, style: style) ? current : .front
    }

    /// Footnote when the style hides areas that hold layers, else nil.
    static func hiddenAreaNotice(design: Design) -> String? {
        let hidden = Area.allCases.filter {
            !ShirtTemplate.isAvailable($0, style: design.style) && !design.layers(in: $0).isEmpty
        }
        guard !hidden.isEmpty else { return nil }
        let names = hidden.map(\.title).joined(separator: ", ")
        return "\(names) prints are hidden for \(design.style.title)"
    }
}
