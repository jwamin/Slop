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

/// Which menu button is highlighted. Starts at the first enabled one on every new screen.
struct MenuSelection: Equatable {
  private var screen: AppScreen?
  private var action: MenuAction?

  /// The highlighted action on `screen`, or `nil` if it has no enabled button.
  func selected(on screen: AppScreen, devices: InputDevices) -> MenuAction? {
    let enabled = MenuItem.items(for: screen, devices: devices).filter(\.isEnabled).map(\.action)
    if self.screen == screen, let action, enabled.contains(action) {
      return action
    }
    return enabled.first
  }

  /// Applies one command and returns the action it asks for, if any.
  mutating func handle(
    _ command: MenuCommand, on screen: AppScreen, devices: InputDevices
  ) -> MenuAction? {
    let enabled = MenuItem.items(for: screen, devices: devices).filter(\.isEnabled).map(\.action)
    let current = selected(on: screen, devices: devices)
    self.screen = screen
    action = current
    guard let current, let index = enabled.firstIndex(of: current) else { return nil }
    switch command {
    case .up: action = enabled[max(index - 1, 0)]
    case .down: action = enabled[min(index + 1, enabled.count - 1)]
    case .select: return current
    case .back: return screen == .paused && enabled.contains(.resume) ? .resume : nil
    case .left, .right: break
    }
    return nil
  }
}
