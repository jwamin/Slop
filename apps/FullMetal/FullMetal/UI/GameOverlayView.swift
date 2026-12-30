import FMCore
import SwiftUI

/// Every screen of the game's interface, to be laid over the rendered world.
///
/// State in, actions out: it holds no game state. Controller and keyboard input go through
/// `MenuSelection.handle(_:on:devices:)`; clicks and touches call `perform` directly.
///
/// The owner stores the selection; this view resets it, so keep the view on screen in every
/// app state, including `.playing`.
struct GameOverlayView: View {
  let screen: AppScreen
  let devices: InputDevices
  let hud: HUDState
  @Binding var selection: MenuSelection
  let perform: (MenuAction) -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    GeometryReader { proxy in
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
      .frame(width: proxy.size.width, height: proxy.size.height)
      .environment(\.interfaceScale, InterfaceScale(window: proxy.size))
    }
    .animation(reduceMotion ? nil : .easeOut(duration: Motion.quick), value: screen)
    .onChange(of: screen) { selection.reset() }
    .onChange(of: devices.isPlayable) { selection.reset() }
    .onChange(of: spoken) { old, new in
      // One message, so a reconnect does not cut itself off.
      if let message = Announcement.message(from: old, to: new, devices: devices) {
        AccessibilityNotification.Announcement(message).post()
      }
    }
  }

  private var spoken: Announcement.State {
    Announcement.State(heading: screen.heading, missing: devices.missing, selected: selectedTitle)
  }

  private var selectedTitle: String? {
    let selected = selection.selected(on: screen, devices: devices)
    return MenuItem.items(for: screen, devices: devices).first { $0.action == selected }?.title
  }
}

#Preview("Title") {
  GameOverlayView(
    screen: .title, devices: InputDevices(hasGamepad: true), hud: HUDState(),
    selection: .constant(MenuSelection()), perform: { _ in })
}

#Preview("Connect input") {
  GameOverlayView(
    screen: .connectInput, devices: InputDevices(hasKeyboard: true), hud: HUDState(),
    selection: .constant(MenuSelection()), perform: { _ in })
}

#Preview("HUD") {
  GameOverlayView(
    screen: .playing, devices: InputDevices(hasGamepad: true),
    hud: HUDState(ammo: 9, magazineSize: 12, enemiesRemaining: 4),
    selection: .constant(MenuSelection()), perform: { _ in })
}

#Preview("Paused") {
  GameOverlayView(
    screen: .paused, devices: InputDevices(), hud: HUDState(),
    selection: .constant(MenuSelection()), perform: { _ in })
}

#Preview("Won") {
  GameOverlayView(
    screen: .ended(won: true), devices: InputDevices(hasGamepad: true), hud: HUDState(),
    selection: .constant(MenuSelection()), perform: { _ in })
}

#Preview("Unsupported") {
  GameOverlayView(
    screen: .unsupported, devices: InputDevices(), hud: HUDState(),
    selection: .constant(MenuSelection()), perform: { _ in })
}
