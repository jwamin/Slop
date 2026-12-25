import FMCore
import SwiftUI

/// The buttons of a menu screen.
struct MenuList: View {
  let screen: AppScreen
  let devices: InputDevices
  let selection: MenuSelection
  let perform: (MenuAction) -> Void

  var body: some View {
    let selected = selection.selected(on: screen, devices: devices)
    VStack(spacing: Space.x2) {
      ForEach(MenuItem.items(for: screen, devices: devices)) { item in
        MenuButton(item: item, isSelected: item.action == selected, perform: perform)
      }
    }
    .frame(maxWidth: Size.menuWidth)
    .padding(.horizontal, Space.x1)
  }
}

/// How to work the menu with the current device.
struct SelectHint: View {
  let scheme: ControlScheme

  var body: some View {
    Text(scheme == .gamepad ? "Press A to select" : "Press Return to select")
      .textRole(.label)
      .foregroundStyle(Palette.navy.color)
  }
}
