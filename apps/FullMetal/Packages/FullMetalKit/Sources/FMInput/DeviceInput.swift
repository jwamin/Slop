import FMCore
import simd

/// Turns device events into the game's `InputSource`.
///
/// Controls: left stick or WASD and arrows move; right stick or mouse look; right trigger,
/// right shoulder or primary mouse button fire; X or R reload; left shoulder, left stick
/// button or Shift sprint; the menu button, Escape or P pause. Menus use the d-pad, left
/// stick, arrows or WASD, with A, Return or Space to select and B or Escape to go back.
///
/// Limitation: devices of one kind are pooled. All gamepads drive the same player, and
/// removing one of several devices of a kind does not change `devices`, so it does not pause.
@MainActor
public final class DeviceInput: InputSource {
  public private(set) var devices = InputDevices()
  public var onDevicesChanged: ((InputDevices) -> Void)?

  /// Dead zones and sensitivities; changes apply from the next poll.
  public var tuning: InputTuning

  private let source: any DeviceEventSource
  private let capture: any PointerCapture

  private var gamepads: [DeviceID: Gamepad] = [:]
  private var mice: Set<DeviceID> = []
  private var miceHoldingPrimary: Set<DeviceID> = []
  private var heldKeys: Set<InputKey> = []

  private var mouseDelta = SIMD2<Float>.zero
  /// Mouse movement since the gamepad was last used.
  private var mouseTravel: Float = 0
  private var firePressed = false
  private var reloadPressed = false
  private var pausePressed = false
  private var menu: [MenuCommand] = []

  /// Creates the input source and starts listening.
  public init(
    source: any DeviceEventSource, pointerCapture: any PointerCapture,
    tuning: InputTuning = InputTuning()
  ) {
    self.source = source
    self.capture = pointerCapture
    self.tuning = tuning
    source.start { [weak self] event in
      self?.receive(event)
    }
  }

  public var pointerLock: PointerLock { capture.pointerLock }

  public var onPointerLockChanged: ((PointerLock) -> Void)? {
    get { capture.onPointerLockChanged }
    set { capture.onPointerLockChanged = newValue }
  }

  public func setPointerCaptured(_ captured: Bool) {
    capture.setPointerCaptured(captured)
  }

  public func poll(deltaTime: Double) -> InputFrame {
    var move = keyboardMove
    var stickLook = SIMD2<Float>.zero
    var fireHeld = !miceHoldingPrimary.isEmpty
    var sprint = heldKeys.contains(.leftShift) || heldKeys.contains(.rightShift)

    for gamepad in gamepads.values {
      move += tuning.shaped(gamepad.state.leftStick)
      let look = tuning.shaped(gamepad.state.rightStick, exponent: tuning.lookExponent)
      if simd_length_squared(look) > simd_length_squared(stickLook) {
        stickLook = look
      }
      fireHeld = fireHeld || gamepad.isFiring
      sprint = sprint || gamepad.state.leftShoulder || gamepad.state.leftStickButton
    }
    let length = simd_length(move)
    if length > 1 {
      move /= length
    }

    // Positive yaw turns left, so rightward input is negative.
    var look = SIMD2(-stickLook.x, stickLook.y) * tuning.stickLookRate * Float(max(deltaTime, 0))
    look += SIMD2(-mouseDelta.x, mouseDelta.y) * tuning.mouseSensitivity
    if tuning.invertsVerticalLook {
      look.y = -look.y
    }

    let frame = InputFrame(
      move: move, look: look, fireHeld: fireHeld, firePressed: firePressed,
      reload: reloadPressed, sprint: sprint, pause: pausePressed, menu: menu)
    mouseDelta = .zero
    firePressed = false
    reloadPressed = false
    pausePressed = false
    menu = []
    return frame
  }

  private var keyboardMove: SIMD2<Float> {
    func axis(_ keys: InputKey...) -> Float {
      keys.contains(where: heldKeys.contains) ? 1 : 0
    }
    let move = SIMD2(
      axis(.d, .rightArrow) - axis(.a, .leftArrow),
      axis(.w, .upArrow) - axis(.s, .downArrow))
    return move == .zero ? move : simd_normalize(move)
  }

  // MARK: - Events

  private func receive(_ event: DeviceEvent) {
    var new = devices
    switch event {
    case .gamepadConnected(let id):
      gamepads[id] = gamepads[id] ?? Gamepad()
    case .gamepadDisconnected(let id):
      gamepads[id] = nil
    case .gamepadChanged(let id, let state):
      if update(id, to: state) {
        new.activeScheme = .gamepad
        mouseTravel = 0
      }
    case .keyboardConnected:
      new.hasKeyboard = true
    case .keyboardDisconnected:
      new.hasKeyboard = false
      heldKeys = []
    case .keyChanged(let key, let isPressed):
      if !isPressed {
        heldKeys.remove(key)
      } else if heldKeys.insert(key).inserted {
        press(key)
        new.activeScheme = .keyboardMouse
      }
    case .mouseConnected(let id):
      mice.insert(id)
    case .mouseDisconnected(let id):
      mice.remove(id)
      miceHoldingPrimary.remove(id)
    case .mouseMoved(let delta):
      mouseDelta += delta
      // A bumped desk must not take the prompts away from a gamepad player.
      mouseTravel = min(mouseTravel + simd_length(delta), Self.mouseSwitchDistance)
      if mouseTravel >= Self.mouseSwitchDistance {
        new.activeScheme = .keyboardMouse
      }
    case .primaryButtonChanged(let id, let isPressed):
      if !isPressed {
        miceHoldingPrimary.remove(id)
      } else if miceHoldingPrimary.insert(id).inserted {
        firePressed = true
        new.activeScheme = .keyboardMouse
      }
    case .focusLost:
      releaseAll()
    }
    new.hasGamepad = !gamepads.isEmpty
    new.hasMouse = !mice.isEmpty
    publish(new)
  }

  private func publish(_ new: InputDevices) {
    var new = new
    // Do not prompt for a scheme that has no device left while the other has one.
    let hasKeyboardOrMouse = new.hasKeyboard || new.hasMouse
    if new.activeScheme == .gamepad, !new.hasGamepad, hasKeyboardOrMouse {
      new.activeScheme = .keyboardMouse
    } else if new.activeScheme == .keyboardMouse, !hasKeyboardOrMouse, new.hasGamepad {
      new.activeScheme = .gamepad
    }
    guard new != devices else { return }
    devices = new
    onDevicesChanged?(new)
  }

  private func press(_ key: InputKey) {
    switch key {
    case .w, .upArrow: menu.append(.up)
    case .s, .downArrow: menu.append(.down)
    case .a, .leftArrow: menu.append(.left)
    case .d, .rightArrow: menu.append(.right)
    case .returnOrEnter, .keypadEnter, .space: menu.append(.select)
    case .r: reloadPressed = true
    case .p: pausePressed = true
    case .escape:
      pausePressed = true
      menu.append(.back)
    case .leftShift, .rightShift: break
    }
  }

  /// Stores a gamepad's state, latching new presses.
  ///
  /// - Returns: Whether the player did something: releases and stick noise do not count.
  private func update(_ id: DeviceID, to state: GamepadState) -> Bool {
    let old = gamepads[id] ?? Gamepad()
    var new = Gamepad(state: state)
    new.isFiring =
      state.rightShoulder
      || state.rightTrigger >= (old.isFiring ? Self.triggerRelease : Self.triggerPress)
    new.stickDirection = stickDirection(state.leftStick, previous: old.stickDirection)
    gamepads[id] = new

    var isActive = false
    func pressed(_ button: KeyPath<GamepadState, Bool>) -> Bool {
      let isNewPress = state[keyPath: button] && !old.state[keyPath: button]
      isActive = isActive || isNewPress
      return isNewPress
    }
    if pressed(\.dpadUp) { menu.append(.up) }
    if pressed(\.dpadDown) { menu.append(.down) }
    if pressed(\.dpadLeft) { menu.append(.left) }
    if pressed(\.dpadRight) { menu.append(.right) }
    if pressed(\.buttonA) { menu.append(.select) }
    if pressed(\.buttonB) { menu.append(.back) }
    if pressed(\.buttonX) { reloadPressed = true }
    if pressed(\.menuButton) { pausePressed = true }
    _ = pressed(\.leftShoulder)
    _ = pressed(\.leftStickButton)
    if let direction = new.stickDirection, direction != old.stickDirection {
      menu.append(direction)
    }
    if new.isFiring, !old.isFiring {
      firePressed = true
      isActive = true
    }
    let movedStick =
      tuning.shaped(state.leftStick) != .zero && state.leftStick != old.state.leftStick
      || tuning.shaped(state.rightStick) != .zero && state.rightStick != old.state.rightStick
    return isActive || movedStick
  }

  /// The menu direction a stick points in, with hysteresis so it does not chatter.
  private func stickDirection(_ stick: SIMD2<Float>, previous: MenuCommand?) -> MenuCommand? {
    let threshold: Float = previous == nil ? 0.6 : 0.4
    guard max(abs(stick.x), abs(stick.y)) >= threshold else { return nil }
    let dominant: MenuCommand =
      if abs(stick.x) > abs(stick.y) {
        stick.x > 0 ? .right : .left
      } else {
        stick.y > 0 ? .up : .down
      }
    // Near a diagonal, stay with the previous direction until the other axis clearly wins.
    let held: Float =
      switch previous {
      case .right: stick.x
      case .left: -stick.x
      case .up: stick.y
      case .down: -stick.y
      case .select, .back, nil: 0
      }
    if held > 0, max(abs(stick.x), abs(stick.y)) - held < Self.axisSwitchMargin {
      return previous
    }
    return dominant
  }

  /// Forgets everything held or pending, keeping the connected devices.
  private func releaseAll() {
    heldKeys = []
    miceHoldingPrimary = []
    gamepads = gamepads.mapValues { _ in Gamepad() }
    mouseDelta = .zero
    mouseTravel = 0
    firePressed = false
    reloadPressed = false
    pausePressed = false
    menu = []
  }

  private static let triggerPress: Float = 0.3
  private static let triggerRelease: Float = 0.2
  private static let axisSwitchMargin: Float = 0.2
  /// In mouse counts.
  private static let mouseSwitchDistance: Float = 20

  private struct Gamepad {
    var state = GamepadState()
    var isFiring = false
    var stickDirection: MenuCommand?
  }
}
