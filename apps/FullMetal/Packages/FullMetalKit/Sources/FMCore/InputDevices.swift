/// A kind of input device.
public enum InputDeviceKind: Sendable, Equatable, CaseIterable {
  case gamepad
  case keyboard
  case mouse
}

/// Which way the player is playing, for button prompts.
public enum ControlScheme: Sendable, Equatable {
  case gamepad
  case keyboardMouse
}

/// The input devices currently connected. Touch never counts.
public struct InputDevices: Sendable, Equatable {
  /// An extended gamepad is connected.
  public var hasGamepad: Bool
  /// A hardware keyboard is connected.
  public var hasKeyboard: Bool
  /// A mouse or trackpad is connected.
  public var hasMouse: Bool
  /// The scheme used most recently.
  public var activeScheme: ControlScheme

  /// Creates a device state; the default is nothing connected.
  public init(
    hasGamepad: Bool = false, hasKeyboard: Bool = false, hasMouse: Bool = false,
    activeScheme: ControlScheme = .gamepad
  ) {
    self.hasGamepad = hasGamepad
    self.hasKeyboard = hasKeyboard
    self.hasMouse = hasMouse
    self.activeScheme = activeScheme
  }

  /// A gamepad, or both keyboard and mouse.
  public var isPlayable: Bool {
    hasGamepad || (hasKeyboard && hasMouse)
  }

  /// Devices that would make the game playable. Empty when it already is.
  /// A gamepad alone is enough; keyboard and mouse are needed together.
  public var missing: [InputDeviceKind] {
    guard !isPlayable else { return [] }
    var kinds: [InputDeviceKind] = [.gamepad]
    if !hasKeyboard { kinds.append(.keyboard) }
    if !hasMouse { kinds.append(.mouse) }
    return kinds
  }
}

/// Whether mouse movement is captured for looking.
public enum PointerLock: Sendable, Equatable {
  /// Capture is not requested.
  case released
  /// Capture is requested and in effect.
  case locked
  /// Capture is requested but not in effect: the system refused it or took it away.
  case unavailable
}

/// A source of input, implemented by FMInput and by test fakes.
///
/// A disconnect is delivered as one update: `activeScheme` never switches away from a device
/// before that device is reported gone.
@MainActor
public protocol InputSource: AnyObject {
  /// The devices connected now.
  var devices: InputDevices { get }
  /// Called on the main actor whenever `devices` changes, including `activeScheme`.
  var onDevicesChanged: ((InputDevices) -> Void)? { get set }

  /// Returns the input since the previous call and consumes it.
  ///
  /// - Parameter deltaTime: Seconds since the previous call, used for stick look rates.
  func poll(deltaTime: Double) -> InputFrame

  /// Asks to hide and lock the pointer during play. The system may refuse.
  func setPointerCaptured(_ captured: Bool)

  /// The result of the latest capture request.
  var pointerLock: PointerLock { get }
  /// Called on the main actor whenever `pointerLock` changes.
  ///
  /// The app sends `AppEvent.pointerLockLost` only for a change from `locked` to
  /// `unavailable`. A refusal that never locked must not pause, or play could never resume.
  var onPointerLockChanged: ((PointerLock) -> Void)? { get set }
}
