/// A discrete menu movement from a controller or keyboard.
public enum MenuCommand: Sendable, Equatable {
  case up
  case down
  case left
  case right
  case select
  case back
}

/// What the player asked for since the previous frame, independent of the device.
///
/// Sensitivity, dead zones and response curves are already applied.
public struct InputFrame: Sendable, Equatable {
  /// `x` is strafe right, `y` is forward. Length is at most 1.
  public var move: SIMD2<Float>
  /// Look delta `(yaw, pitch)` in radians: positive turns left and looks up.
  /// Stick rates are already multiplied by the frame's duration.
  public var look: SIMD2<Float>
  /// Fire is down now.
  public var fireHeld: Bool
  /// Fire was pressed since the previous frame, even if already released.
  public var firePressed: Bool
  /// Reload was pressed.
  public var reload: Bool
  /// Sprint is held.
  public var sprint: Bool
  /// Pause was pressed.
  public var pause: Bool
  /// Menu movements, oldest first.
  public var menu: [MenuCommand]

  /// Creates a frame; the defaults mean "no input".
  public init(
    move: SIMD2<Float> = .zero, look: SIMD2<Float> = .zero,
    fireHeld: Bool = false, firePressed: Bool = false, reload: Bool = false,
    sprint: Bool = false, pause: Bool = false, menu: [MenuCommand] = []
  ) {
    self.move = move
    self.look = look
    self.fireHeld = fireHeld
    self.firePressed = firePressed
    self.reload = reload
    self.sprint = sprint
    self.pause = pause
    self.menu = menu
  }

  /// Whether the weapon should try to fire.
  public var fire: Bool {
    fireHeld || firePressed
  }

  /// Folds a later frame into this one, for frames that arrive between simulation ticks.
  public mutating func merge(_ newer: InputFrame) {
    move = newer.move
    look += newer.look
    fireHeld = newer.fireHeld
    firePressed = firePressed || newer.firePressed
    reload = reload || newer.reload
    sprint = newer.sprint
    pause = pause || newer.pause
    menu += newer.menu
  }

  /// Clears what must act only once. Call after a simulation tick has used the frame.
  public mutating func consumeTransients() {
    look = .zero
    firePressed = false
    reload = false
    pause = false
    menu = []
  }
}
