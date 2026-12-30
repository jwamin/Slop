/// The screen the app is showing.
public enum AppScreen: Sendable, Equatable {
  /// This device or the simulator cannot run the renderer. Final.
  case unsupported
  case connectInput
  case title
  case playing
  /// Show `AppState.devices.missing`; resume and restart are ignored while it is not empty.
  case paused
  /// Show `AppState.devices.missing`; restart is ignored while it is not empty.
  case ended(won: Bool)
}

/// What a menu button asks for.
public enum MenuAction: Sendable, Equatable {
  case start
  case resume
  case restart
  case quitToTitle
}

/// Something that can change the app state.
public enum AppEvent: Sendable, Equatable {
  case devicesChanged(InputDevices)
  case menu(MenuAction)
  /// The pause button was pressed; it toggles between playing and paused.
  case pauseRequested
  /// The window or scene lost focus.
  case focusLost
  /// The pointer was locked and no longer is, although still wanted.
  case pointerLockLost
  case matchEnded(won: Bool)
}

/// Work the app must do after a state change.
public enum AppEffect: Sendable, Equatable {
  /// Reset the simulation and start playing.
  case startNewMatch
}

/// Screen and pause logic. The simulation advances only while `screen == .playing`.
public struct AppState: Sendable, Equatable {
  public private(set) var screen: AppScreen
  public private(set) var devices: InputDevices

  /// Creates the state at launch.
  public init(isSupported: Bool, devices: InputDevices = InputDevices()) {
    self.devices = devices
    if !isSupported {
      screen = .unsupported
    } else {
      screen = devices.isPlayable ? .title : .connectInput
    }
  }

  /// Applies an event and returns any work to do. Events that do not apply are ignored.
  public mutating func handle(_ event: AppEvent) -> AppEffect? {
    var lostActiveDevices = false
    if case .devicesChanged(let new) = event {
      lostActiveDevices = !new.isPlayable || new.lostDevices(of: devices.activeScheme, in: devices)
      devices = new
    }
    guard screen != .unsupported else { return nil }

    switch (screen, event) {
    case (.connectInput, .devicesChanged) where devices.isPlayable:
      screen = .title
    case (.title, .devicesChanged) where !devices.isPlayable:
      screen = .connectInput
    case (.playing, .devicesChanged) where lostActiveDevices:
      screen = .paused
    case (.playing, .pauseRequested), (.playing, .focusLost):
      screen = .paused
    case (.playing, .pointerLockLost) where devices.activeScheme == .keyboardMouse:
      screen = .paused
    case (.paused, .pauseRequested) where devices.isPlayable:
      screen = .playing
    case (.playing, .matchEnded(let won)):
      screen = .ended(won: won)
    case (.title, .menu(.start)), (.paused, .menu(.restart)), (.ended, .menu(.restart)):
      guard devices.isPlayable else { return nil }
      screen = .playing
      return .startNewMatch
    case (.paused, .menu(.resume)) where devices.isPlayable:
      screen = .playing
    case (.paused, .menu(.quitToTitle)), (.ended, .menu(.quitToTitle)):
      screen = devices.isPlayable ? .title : .connectInput
    default:
      break
    }
    return nil
  }
}

extension InputDevices {
  /// Whether a device that `scheme` used in `previous` is gone now.
  fileprivate func lostDevices(of scheme: ControlScheme, in previous: InputDevices) -> Bool {
    switch scheme {
    case .gamepad:
      previous.hasGamepad && !hasGamepad
    case .keyboardMouse:
      (previous.hasKeyboard && !hasKeyboard) || (previous.hasMouse && !hasMouse)
    }
  }
}
