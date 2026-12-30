import FMCore
import SwiftUI

/// The pause and end menus, over the frozen game.
struct PauseEndView: View {
  /// `.paused` or `.ended`.
  let screen: AppScreen
  let devices: InputDevices
  let selection: MenuSelection
  let perform: (MenuAction) -> Void

  @Environment(\.interfaceScale) private var scaled

  private var focus: AnyHashable? {
    if let row = selection.readingRow(on: screen, devices: devices) {
      return ControlRow(index: row)
    }
    return selection.selected(on: screen, devices: devices)
  }

  var body: some View {
    ZStack {
      Palette.navy.color.opacity(Opacity.scrim).ignoresSafeArea()
      MenuScaffold(focus: focus) {
        VStack(spacing: scaled(scaled.isCompact ? Space.x2 : Space.x4)) {
          header
          if !devices.isPlayable { panel }
          menu
          if devices.isPlayable && screen == .paused {
            ControlsCard(scheme: devices.activeScheme)
          }
        }
      } short: {
        HStack(spacing: scaled(Space.x4)) {
          VStack(spacing: scaled(Space.x2)) {
            header
            if !devices.isPlayable {
              panel
            } else if screen == .paused {
              ControlsCard(scheme: devices.activeScheme)
            }
          }
          menu
        }
      }
    }
  }

  private var panel: some View {
    DevicePanel(devices: devices, isCompact: scaled.isCompact)
  }

  private var header: some View {
    let (fill, symbol): (Swatch, String) =
      switch screen {
      case .ended(won: true): (Palette.mint, "flag.checkered")
      case .ended(won: false): (Palette.tomato, "bolt.trianglebadge.exclamationmark.fill")
      default: (Palette.sunny, "pause.fill")
      }
    return HeaderBlock(
      title: screen.heading ?? "", fill: fill, symbol: symbol,
      role: scaled.isCompact ? .title : .hero)
  }

  private var menu: some View {
    VStack(spacing: scaled(Space.x2)) {
      MenuList(screen: screen, devices: devices, selection: selection, perform: perform)
      HintBlock(text: hint)
    }
  }

  private var hint: LocalizedStringKey {
    if devices.isPlayable {
      devices.activeScheme.selectHint
    } else if screen == .paused {
      "Reconnect to keep playing"
    } else {
      "Reconnect to restart"
    }
  }
}
