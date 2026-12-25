import FMCore
import SwiftUI

/// Every screen of the game's interface, to be laid over the rendered world.
///
/// State in, actions out: it holds no game state. Controller and keyboard input go through
/// `MenuSelection.handle(_:on:devices:)`; clicks and touches call `perform` directly.
struct GameOverlayView: View {
  let screen: AppScreen
  let devices: InputDevices
  let hud: HUDState
  let selection: MenuSelection
  let perform: (MenuAction) -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      switch screen {
      case .unsupported:
        UnsupportedView()
      case .connectInput:
        ConnectInputView(devices: devices)
      case .title:
        TitleView(devices: devices, selection: selection, perform: perform)
      case .playing:
        HUDView(state: hud)
      case .paused, .ended:
        PauseEndView(screen: screen, devices: devices, selection: selection, perform: perform)
      }
    }
    .animation(reduceMotion ? nil : .easeOut(duration: Motion.quick), value: screen)
  }
}

#Preview("Title") {
  GameOverlayView(
    screen: .title, devices: InputDevices(hasGamepad: true), hud: HUDState(),
    selection: MenuSelection(), perform: { _ in })
}

#Preview("Connect input") {
  GameOverlayView(
    screen: .connectInput, devices: InputDevices(hasKeyboard: true), hud: HUDState(),
    selection: MenuSelection(), perform: { _ in })
}

#Preview("HUD") {
  GameOverlayView(
    screen: .playing, devices: InputDevices(hasGamepad: true),
    hud: HUDState(ammo: 9, magazineSize: 12, enemiesRemaining: 4),
    selection: MenuSelection(), perform: { _ in })
}

#Preview("Paused") {
  GameOverlayView(
    screen: .paused, devices: InputDevices(), hud: HUDState(),
    selection: MenuSelection(), perform: { _ in })
}

#Preview("Won") {
  GameOverlayView(
    screen: .ended(won: true), devices: InputDevices(hasGamepad: true), hud: HUDState(),
    selection: MenuSelection(), perform: { _ in })
}

#Preview("Unsupported") {
  GameOverlayView(
    screen: .unsupported, devices: InputDevices(), hud: HUDState(),
    selection: MenuSelection(), perform: { _ in })
}
