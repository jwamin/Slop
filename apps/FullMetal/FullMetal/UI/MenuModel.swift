import FMCore
import Foundation

#if canImport(UIKit)
  import UIKit
#endif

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
///
/// At accessibility text sizes the controls card is off screen below the buttons, so moving down
/// past the last button reads it row by row. Nothing is highlighted meanwhile; up returns.
struct MenuSelection: Equatable {
  private var screen: AppScreen?
  private var action: MenuAction?
  private var wasPlayable = true
  private var row: Int?

  /// Forgets the highlight. `GameOverlayView` calls this whenever the screen or
  /// `devices.isPlayable` changes, so nothing carries over to the next visit.
  mutating func reset() {
    self = MenuSelection()
  }

  static var usesAccessibilityText: Bool {
    #if canImport(UIKit)
      UIApplication.shared.preferredContentSizeCategory.isAccessibilityCategory
    #else
      false
    #endif
  }

  /// The row of the controls card being read, if any.
  func readingRow(on screen: AppScreen, devices: InputDevices) -> Int? {
    self.screen == screen && wasPlayable == devices.isPlayable ? row : nil
  }

  /// The highlighted action on `screen`, if any.
  func selected(on screen: AppScreen, devices: InputDevices) -> MenuAction? {
    if readingRow(on: screen, devices: devices) != nil {
      return nil
    }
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
    _ command: MenuCommand, on screen: AppScreen, devices: InputDevices,
    usesAccessibilityText: Bool = MenuSelection.usesAccessibilityText
  ) -> MenuAction? {
    if let reading = readingRow(on: screen, devices: devices) {
      let last = ControlBinding.bindings(for: devices.activeScheme).count - 1
      switch command {
      case .up: row = reading > 0 ? reading - 1 : nil
      case .down: row = min(reading + 1, last)
      // Returns to the buttons; nothing off screen may be activated.
      case .select: row = nil
      case .back: return screen == .paused ? .resume : nil
      case .left, .right: break
      }
      return nil
    }
    row = nil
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
    case .down:
      let hasCard = devices.isPlayable && (screen == .title || screen == .paused)
      if index == enabled.count - 1, usesAccessibilityText, hasCard {
        row = 0
      } else {
        action = enabled[min(index + 1, enabled.count - 1)]
      }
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
