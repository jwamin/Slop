import FMCore
import SwiftUI

/// The buttons of a menu screen.
struct MenuList: View {
  let screen: AppScreen
  let devices: InputDevices
  let selection: MenuSelection
  let perform: (MenuAction) -> Void

  @ScaledMetric(relativeTo: .title2) private var width = Size.menuWidth
  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    let selected = selection.selected(on: screen, devices: devices)
    VStack(spacing: scaled(Space.x2)) {
      ForEach(MenuItem.items(for: screen, devices: devices)) { item in
        MenuButton(item: item, isSelected: item.action == selected, perform: perform)
      }
    }
    .frame(maxWidth: scaled(width))
    .padding(.horizontal, scaled(Space.x1))
  }
}

/// A line of help under a menu, on its own block.
struct HintBlock: View {
  let text: LocalizedStringKey

  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    Text(text)
      .textRole(.label)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .foregroundStyle(Palette.navy.color)
      .padding(.horizontal, scaled(Space.x2))
      .padding(.vertical, scaled(Space.half))
      .block(Palette.cream, radius: Radius.small)
  }
}

extension ControlScheme {
  /// How to work a menu. Names no vendor's button letters.
  var selectHint: LocalizedStringKey {
    switch self {
    case .gamepad: "Press the bottom button to select"
    case .keyboardMouse: "Press Return to select"
    }
  }
}
