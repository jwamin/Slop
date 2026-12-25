/// Something a device did, as reported by a `DeviceEventSource`.
public enum DeviceEvent: Sendable, Equatable {
  /// An extended gamepad is available.
  case gamepadConnected(DeviceID)
  /// A gamepad went away, with anything it was holding.
  case gamepadDisconnected(DeviceID)
  /// The full state of a gamepad after any of its elements changed.
  case gamepadChanged(DeviceID, GamepadState)
  /// Hardware keyboards are coalesced: sent when the first appears.
  case keyboardConnected
  /// Sent when the last hardware keyboard goes away.
  case keyboardDisconnected
  case keyChanged(InputKey, isPressed: Bool)
  case mouseConnected(DeviceID)
  case mouseDisconnected(DeviceID)
  /// Raw movement in mouse counts; `x` is right, `y` is up.
  case mouseMoved(SIMD2<Float>)
  case primaryButtonChanged(DeviceID, isPressed: Bool)
  /// The app stopped receiving input, so releases may never arrive.
  case focusLost
}

/// Identifies one connected device among others of its kind.
public struct DeviceID: Sendable, Hashable {
  public var rawValue: Int

  /// Wraps a value that is unique while the device is connected.
  public init(_ rawValue: Int) {
    self.rawValue = rawValue
  }
}

/// A keyboard key that means something to the game.
public enum InputKey: Sendable, Hashable, CaseIterable {
  case w
  case a
  case s
  case d
  case r
  case p
  case upArrow
  case downArrow
  case leftArrow
  case rightArrow
  case leftShift
  case rightShift
  case escape
  case returnOrEnter
  case keypadEnter
  case space
}
