import FMCore
import Foundation

/// One button of a menu screen.
struct MenuItem: Equatable, Identifiable {
  let action: MenuAction
  let isEnabled: Bool

  var id: String { title }

  var title: String {
    switch action {
    case .start: String(localized: "Start")
    case .resume: String(localized: "Resume")
    case .restart: String(localized: "Restart")
    case .quitToTitle: String(localized: "Quit to title")
    }
  }

  /// The buttons of `screen`, top to bottom. Actions `AppState` would ignore are disabled.
  static func items(for screen: AppScreen, devices: InputDevices) -> [MenuItem] {
    let actions: [MenuAction] =
      switch screen {
      case .title: [.start]
      case .paused: [.resume, .restart, .quitToTitle]
      case .ended: [.restart, .quitToTitle]
      case .unsupported, .connectInput, .playing: []
      }
    return actions.map {
      MenuItem(action: $0, isEnabled: $0 == .quitToTitle || devices.isPlayable)
    }
  }
}

/// Which menu button is highlighted.
///
/// Starts at the first button on every new screen. While devices are missing nothing is
/// highlighted until the player moves, so a stray press cannot quit; when they return the
/// highlight goes back to the first button.
struct MenuSelection: Equatable {
  private var screen: AppScreen?
  private var action: MenuAction?
  private var wasPlayable = true

  /// The highlighted action on `screen`, if any.
  func selected(on screen: AppScreen, devices: InputDevices) -> MenuAction? {
    let enabled = enabledActions(on: screen, devices: devices)
    if self.screen == screen, wasPlayable == devices.isPlayable, let action,
      enabled.contains(action)
    {
      return action
    }
    return devices.isPlayable ? enabled.first : nil
  }

  /// Applies one command and returns the action it asks for, if any.
  mutating func handle(
    _ command: MenuCommand, on screen: AppScreen, devices: InputDevices
  ) -> MenuAction? {
    let enabled = enabledActions(on: screen, devices: devices)
    let current = selected(on: screen, devices: devices)
    self.screen = screen
    wasPlayable = devices.isPlayable
    action = current
    guard let current, let index = enabled.firstIndex(of: current) else {
      // The first move only highlights.
      if command == .up || command == .down {
        action = enabled.first
      }
      return nil
    }
    switch command {
    case .up: action = enabled[max(index - 1, 0)]
    case .down: action = enabled[min(index + 1, enabled.count - 1)]
    case .select: return current
    case .back: return screen == .paused && enabled.contains(.resume) ? .resume : nil
    case .left, .right: break
    }
    return nil
  }

  private func enabledActions(on screen: AppScreen, devices: InputDevices) -> [MenuAction] {
    MenuItem.items(for: screen, devices: devices).filter(\.isEnabled).map(\.action)
  }
}
