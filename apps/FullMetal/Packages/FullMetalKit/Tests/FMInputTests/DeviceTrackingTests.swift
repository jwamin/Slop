import FMCore
import FMInput
import Testing

@MainActor
struct DeviceTrackingTests {
  @Test(arguments: [false, true], [false, true])
  func playableNeedsGamepadOrBothKeyboardAndMouse(keyboard: Bool, mouse: Bool) {
    for gamepad in [false, true] {
      let rig = Rig()
      if gamepad { rig.connectGamepad() }
      if keyboard { rig.source.send(.keyboardConnected) }
      if mouse { rig.source.send(.mouseConnected(rig.mouse)) }
      #expect(rig.input.devices.hasGamepad == gamepad)
      #expect(rig.input.devices.hasKeyboard == keyboard)
      #expect(rig.input.devices.hasMouse == mouse)
      #expect(rig.input.devices.isPlayable == (gamepad || (keyboard && mouse)))
    }
  }

  @Test func schemeFollowsTheDeviceInUse() {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    #expect(rig.input.devices.activeScheme == .keyboardMouse)

    rig.connectGamepad()
    #expect(rig.input.devices.activeScheme == .keyboardMouse)
    rig.gamepad(GamepadState(buttonA: true))
    #expect(rig.input.devices.activeScheme == .gamepad)

    rig.source.send(.mouseMoved([30, 0]))
    #expect(rig.input.devices.activeScheme == .keyboardMouse)
  }

  @Test func mouseMustTravelBeforeTakingOverFromAGamepad() {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    rig.connectGamepad()
    rig.gamepad(GamepadState(buttonA: true))

    rig.source.send(.mouseMoved([8, 0]), .mouseMoved([0, -8]))
    #expect(rig.input.devices.activeScheme == .gamepad)
    // Using the gamepad starts the count again.
    rig.gamepad(GamepadState(buttonB: true))
    rig.source.send(.mouseMoved([8, 0]), .mouseMoved([-8, 0]))
    #expect(rig.input.devices.activeScheme == .gamepad)
    // Small movements still aim.
    #expect(rig.poll().look != .zero)
    rig.source.send(.mouseMoved([8, 0]))
    #expect(rig.input.devices.activeScheme == .keyboardMouse)
  }

  @Test func releasesAndStickNoiseDoNotChangeScheme() {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    rig.connectGamepad()
    rig.gamepad(GamepadState(buttonA: true))
    rig.key(.w)

    rig.gamepad(GamepadState(leftStick: [0.05, 0.05]))
    rig.gamepad(GamepadState())
    #expect(rig.input.devices.activeScheme == .keyboardMouse)
  }

  @Test(arguments: [ControlScheme.gamepad, .keyboardMouse])
  func disconnectIsOneUpdateAndPausesPlay(scheme: ControlScheme) {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    rig.connectGamepad()
    if scheme == .gamepad {
      rig.gamepad(GamepadState(rightTrigger: 1))
    } else {
      rig.key(.w)
    }
    var app = AppState(isSupported: true, devices: rig.input.devices)
    _ = app.handle(.menu(.start))
    var updates: [InputDevices] = []
    rig.input.onDevicesChanged = { devices in
      updates.append(devices)
      _ = app.handle(.devicesChanged(devices))
    }

    rig.source.send(
      scheme == .gamepad ? .gamepadDisconnected(rig.pad) : .mouseDisconnected(rig.mouse))

    #expect(updates.count == 1)
    #expect(app.screen == .paused)
  }

  @Test func disconnectReleasesWhatWasHeld() {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    rig.connectGamepad()
    rig.gamepad(GamepadState(leftStick: [0, 1], rightTrigger: 1))
    rig.key(.d)
    rig.source.send(.primaryButtonChanged(rig.mouse, isPressed: true))

    rig.source.send(
      .gamepadDisconnected(rig.pad), .keyboardDisconnected, .mouseDisconnected(rig.mouse))

    let frame = rig.poll()
    #expect(frame.move == .zero)
    #expect(!frame.fireHeld)
    #expect(!rig.input.devices.isPlayable)
  }

  @Test func unchangedDevicesAreNotReportedAgain() {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    var count = 0
    rig.input.onDevicesChanged = { _ in count += 1 }
    rig.key(.w)
    rig.key(.w, false)
    rig.source.send(.mouseMoved([1, 1]))
    #expect(count == 0)
  }

  @Test func pointerCaptureIsForwarded() {
    let rig = Rig()
    var states: [PointerLock] = []
    rig.input.onPointerLockChanged = { states.append($0) }
    rig.input.setPointerCaptured(true)
    #expect(rig.input.pointerLock == .locked)
    rig.input.setPointerCaptured(false)
    #expect(states == [.locked, .released])
  }
}
