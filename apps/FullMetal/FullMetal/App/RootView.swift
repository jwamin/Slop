import FMCore
import SwiftUI

/// The rendered world with the interface over it.
struct RootView: View {
  let model: GameModel

  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      switch model.status {
      case .loading:
        IslandBackdrop()
        ProgressView()
          .controlSize(.large)
          .padding(Space.x3)
          .block(Palette.cream)
          .accessibilityLabel("Loading")
      case .unsupported:
        overlay(screen: .unsupported, devices: InputDevices(), hud: HUDState())
      case .ready(let session):
        #if !targetEnvironment(simulator)
          if let loop = model.renderLoop {
            MetalView(loop: loop).ignoresSafeArea()
          }
        #endif
        SessionOverlay(session: session)
      }
    }
    .task { await model.load() }
    // Also when it changes while running.
    .onChange(of: reduceMotion, initial: true) { _, reduces in
      model.setReducesMotion(reduces)
    }
    // Initially too: the app may be launched without being on screen.
    .onChange(of: scenePhase, initial: true) { _, phase in
      model.setActive(phase == .active, isVisible: phase != .background)
    }
    #if os(macOS)
      // Scene phase does not follow app or window focus on the Mac.
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)
      ) { _ in model.loseFocus() }
      .onReceive(
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)
      ) { _ in model.loseFocus() }
    #endif
  }

  private func overlay(screen: AppScreen, devices: InputDevices, hud: HUDState) -> some View {
    GameOverlayView(
      screen: screen, devices: devices, hud: hud, selection: .constant(MenuSelection()),
      perform: { _ in })
  }
}

/// The interface of a running game. Stays on screen in every app state.
private struct SessionOverlay: View {
  @Bindable var session: GameSession

  var body: some View {
    GameOverlayView(
      screen: session.state.screen, devices: session.state.devices, hud: session.hud,
      selection: $session.selection, perform: session.perform)
  }
}
