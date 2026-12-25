import FMCore
import SwiftUI

/// The pause and end menus, over the frozen game.
struct PauseEndView: View {
  /// `.paused` or `.ended`.
  let screen: AppScreen
  let devices: InputDevices
  let selection: MenuSelection
  let perform: (MenuAction) -> Void

  var body: some View {
    ZStack {
      Palette.navy.color.opacity(Opacity.scrim).ignoresSafeArea()
      MenuScaffold { isCompact in
        VStack(spacing: isCompact ? Space.x2 : Space.x4) {
          header(isCompact: isCompact)
          if !devices.isPlayable { DevicePanel(devices: devices, isCompact: isCompact) }
          menu
        }
      } short: { isCompact in
        HStack(spacing: Space.x4) {
          VStack(spacing: Space.x2) {
            header(isCompact: isCompact)
            if !devices.isPlayable { DevicePanel(devices: devices, isCompact: isCompact) }
          }
          menu
        }
      }
    }
  }

  @ViewBuilder private func header(isCompact: Bool) -> some View {
    let role: TextRole = isCompact ? .title : .hero
    switch screen {
    case .ended(won: true):
      HeaderBlock(
        title: "Island saved!", fill: Palette.mint, symbol: "flag.checkered", role: role)
    case .ended(won: false):
      HeaderBlock(
        title: "Overrun!", fill: Palette.tomato, symbol: "bolt.trianglebadge.exclamationmark.fill",
        role: role)
    default:
      HeaderBlock(title: "Paused", fill: Palette.sunny, symbol: "pause.fill", role: role)
    }
  }

  private var menu: some View {
    VStack(spacing: Space.x2) {
      MenuList(screen: screen, devices: devices, selection: selection, perform: perform)
      Group {
        if devices.isPlayable {
          SelectHint(scheme: devices.activeScheme)
        } else {
          Text("Reconnect to keep playing")
            .textRole(.label)
            .foregroundStyle(Palette.navy.color)
        }
      }
      .padding(.horizontal, Space.x2)
      .padding(.vertical, Space.half)
      .block(Palette.cream, radius: Radius.small)
    }
  }
}
