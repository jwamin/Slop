/// The parts of an extended gamepad the game reads.
public struct GamepadState: Sendable, Equatable {
  /// Raw stick position; `x` is right, `y` is up, each in -1...1.
  public var leftStick: SIMD2<Float>
  /// Raw stick position; `x` is right, `y` is up, each in -1...1.
  public var rightStick: SIMD2<Float>
  /// Analogue value in 0...1.
  public var rightTrigger: Float
  public var rightShoulder: Bool
  public var leftShoulder: Bool
  public var leftStickButton: Bool
  public var buttonA: Bool
  public var buttonB: Bool
  public var buttonX: Bool
  public var menuButton: Bool
  public var dpadUp: Bool
  public var dpadDown: Bool
  public var dpadLeft: Bool
  public var dpadRight: Bool

  /// Creates a state; the default is a gamepad at rest.
  public init(
    leftStick: SIMD2<Float> = .zero, rightStick: SIMD2<Float> = .zero, rightTrigger: Float = 0,
    rightShoulder: Bool = false, leftShoulder: Bool = false, leftStickButton: Bool = false,
    buttonA: Bool = false, buttonB: Bool = false, buttonX: Bool = false, menuButton: Bool = false,
    dpadUp: Bool = false, dpadDown: Bool = false, dpadLeft: Bool = false, dpadRight: Bool = false
  ) {
    self.leftStick = leftStick
    self.rightStick = rightStick
    self.rightTrigger = rightTrigger
    self.rightShoulder = rightShoulder
    self.leftShoulder = leftShoulder
    self.leftStickButton = leftStickButton
    self.buttonA = buttonA
    self.buttonB = buttonB
    self.buttonX = buttonX
    self.menuButton = menuButton
    self.dpadUp = dpadUp
    self.dpadDown = dpadDown
    self.dpadLeft = dpadLeft
    self.dpadRight = dpadRight
  }
}
