import FMCore
import SwiftUI

/// One action and what does it.
struct ControlBinding: Equatable, Identifiable {
  let action: String
  let input: String

  var id: String { action }

  static func bindings(for scheme: ControlScheme) -> [ControlBinding] {
    let pairs: [(String, String)] =
      switch scheme {
      case .gamepad:
        [
          (String(localized: "Move"), String(localized: "Left stick")),
          (String(localized: "Look"), String(localized: "Right stick")),
          (String(localized: "Fire"), String(localized: "RT or RB")),
          (String(localized: "Reload"), String(localized: "Left face button")),
          (String(localized: "Sprint"), String(localized: "LB or click left stick")),
          (String(localized: "Pause"), String(localized: "Menu")),
        ]
      case .keyboardMouse:
        [
          (String(localized: "Move"), String(localized: "WASD or arrows")),
          (String(localized: "Look"), String(localized: "Mouse")),
          (String(localized: "Fire"), String(localized: "Left button")),
          (String(localized: "Reload"), String(localized: "R")),
          (String(localized: "Sprint"), String(localized: "Shift")),
          (String(localized: "Pause"), String(localized: "Esc or P")),
        ]
      }
    return pairs.map { ControlBinding(action: $0.0, input: $0.1) }
  }
}

/// The scroll target of one row of the card.
struct ControlRow: Hashable {
  let index: Int
}

/// The controls for the device in use.
struct ControlsCard: View {
  let scheme: ControlScheme

  @ScaledMetric(relativeTo: .body) private var width = Size.menuWidth
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    let row =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading))
      : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: scaled(Space.x2)))
    VStack(alignment: .leading, spacing: scaled(Space.half)) {
      let bindings = ControlBinding.bindings(for: scheme)
      ForEach(Array(bindings.enumerated()), id: \.element.id) { index, binding in
        row {
          Text(binding.action).textRole(.label)
          if !typeSize.isAccessibilitySize {
            Spacer(minLength: 0)
          }
          Text(binding.input).textRole(.body)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .id(ControlRow(index: index))
      }
    }
    .foregroundStyle(Palette.navy.color)
    .padding(scaled(Space.x2))
    .frame(idealWidth: scaled(width), maxWidth: scaled(width))
    .block(Palette.cream)
  }
}
