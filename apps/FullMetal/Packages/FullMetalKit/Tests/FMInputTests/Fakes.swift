import FMCore
import FMInput

@MainActor
final class FakeDeviceSource: DeviceEventSource {
  private var handler: ((DeviceEvent) -> Void)?

  func start(sending handler: @escaping (DeviceEvent) -> Void) {
    self.handler = handler
  }

  func send(_ events: DeviceEvent...) {
    for event in events {
      handler?(event)
    }
  }
}

@MainActor
final class FakePointerCapture: PointerCapture {
  var onPointerLockChanged: ((PointerLock) -> Void)?
  private(set) var pointerLock = PointerLock.released {
    didSet { onPointerLockChanged?(pointerLock) }
  }

  func setPointerCaptured(_ captured: Bool) {
    pointerLock = captured ? .locked : .released
  }
}

@MainActor
struct Rig {
  let source = FakeDeviceSource()
  let capture = FakePointerCapture()
  let input: DeviceInput
  let pad = DeviceID(1)
  let mouse = DeviceID(2)

  init() {
    input = DeviceInput(source: source, pointerCapture: capture)
  }

  func connectGamepad() {
    source.send(.gamepadConnected(pad))
  }

  func connectKeyboardAndMouse() {
    source.send(.keyboardConnected, .mouseConnected(mouse))
  }

  func gamepad(_ state: GamepadState) {
    source.send(.gamepadChanged(pad, state))
  }

  func key(_ key: InputKey, _ isPressed: Bool = true) {
    source.send(.keyChanged(key, isPressed: isPressed))
  }

  func poll() -> InputFrame {
    input.poll(deltaTime: 0.5)
  }
}
