import FMCore
import FMInput
import Testing
import simd

@MainActor
struct MappingTests {
  @Test func deadZoneIsRadialAndKeepsDirection() {
    let tuning = InputTuning()
    #expect(tuning.shaped([0.1, 0.1]) == .zero)
    let shaped = tuning.shaped([0.4, 0.3])
    #expect(abs(shaped.y / shaped.x - 0.75) < 1e-5)
    #expect(abs(simd_length(shaped) - 0.4375) < 1e-5)
    #expect(abs(simd_length(tuning.shaped([1, 1])) - 1) < 1e-5)
    #expect(abs(simd_length(tuning.shaped([0.4, 0.3], exponent: 2)) - 0.4375 * 0.4375) < 1e-5)
  }

  @Test func rightStickLooksAtARate() {
    let rig = Rig()
    rig.connectGamepad()
    rig.gamepad(GamepadState(rightStick: [1, 0]))
    let tuning = rig.input.tuning
    let expected = -tuning.stickLookRate.x * 0.5
    #expect(abs(rig.poll().look.x - expected) < 1e-5)
    // Held sticks keep turning.
    #expect(abs(rig.poll().look.x - expected) < 1e-5)
    rig.gamepad(GamepadState(rightStick: [0, 1]))
    #expect(rig.poll().look.y > 0)
  }

  @Test func mouseDeltasAreConsumedOnce() {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    rig.source.send(.mouseMoved([10, 4]), .mouseMoved([10, 0]))
    let sensitivity = rig.input.tuning.mouseSensitivity
    #expect(rig.poll().look == SIMD2(-20, 4) * sensitivity)
    #expect(rig.poll().look == .zero)
  }

  @Test func verticalLookCanBeInverted() {
    let rig = Rig()
    rig.input.tuning.invertsVerticalLook = true
    rig.source.send(.mouseMoved([0, 8]))
    #expect(rig.poll().look.y < 0)
  }

  @Test func keysMoveAtUnitSpeed() {
    let rig = Rig()
    rig.key(.w)
    rig.key(.d)
    #expect(abs(simd_length(rig.poll().move) - 1) < 1e-5)
    rig.key(.w, false)
    #expect(rig.poll().move == [1, 0])
    rig.key(.a)
    #expect(rig.poll().move == .zero)
  }

  @Test func stickAndKeysNeverExceedUnitLength() {
    let rig = Rig()
    rig.connectGamepad()
    rig.gamepad(GamepadState(leftStick: [0, 1]))
    rig.key(.w)
    #expect(rig.poll().move == [0, 1])
  }

  @Test func shortTapsAreNotLost() {
    let rig = Rig()
    rig.connectGamepad()
    rig.gamepad(GamepadState(rightTrigger: 1, buttonX: true, menuButton: true))
    rig.gamepad(GamepadState())
    let frame = rig.poll()
    #expect(frame.firePressed && !frame.fireHeld)
    #expect(frame.reload)
    #expect(frame.pause)
    #expect(rig.poll() == InputFrame())
  }

  @Test func triggerHasHysteresis() {
    let rig = Rig()
    rig.connectGamepad()
    rig.gamepad(GamepadState(rightTrigger: 0.25))
    #expect(!rig.poll().fire)
    rig.gamepad(GamepadState(rightTrigger: 0.35))
    #expect(rig.poll().firePressed)
    rig.gamepad(GamepadState(rightTrigger: 0.25))
    let frame = rig.poll()
    #expect(frame.fireHeld && !frame.firePressed)
    rig.gamepad(GamepadState(rightTrigger: 0.1))
    #expect(!rig.poll().fire)
  }

  @Test func mouseButtonFires() {
    let rig = Rig()
    rig.source.send(.primaryButtonChanged(rig.mouse, isPressed: true))
    #expect(rig.poll().firePressed)
    let held = rig.poll()
    #expect(held.fireHeld && !held.firePressed)
  }

  @Test func sprintIsHeld() {
    let rig = Rig()
    rig.key(.leftShift)
    rig.key(.rightShift)
    rig.key(.leftShift, false)
    #expect(rig.poll().sprint)
    rig.key(.rightShift, false)
    #expect(!rig.poll().sprint)
  }

  @Test func menuCommandsArriveInOrderOncePerPush() {
    let rig = Rig()
    rig.connectGamepad()
    rig.gamepad(GamepadState(leftStick: [0, -0.8]))
    rig.gamepad(GamepadState(leftStick: [0, -0.5]))
    rig.gamepad(GamepadState())
    rig.gamepad(GamepadState(dpadRight: true))
    rig.gamepad(GamepadState(buttonA: true))
    rig.key(.upArrow)
    rig.key(.returnOrEnter)
    #expect(rig.poll().menu == [.down, .right, .select, .up, .select])
  }

  @Test func diagonalStickDoesNotChatterBetweenDirections() {
    let rig = Rig()
    rig.connectGamepad()
    for stick: SIMD2<Float> in [[0.7, 0.68], [0.68, 0.72], [0.72, 0.68], [0.65, 0.75]] {
      rig.gamepad(GamepadState(leftStick: stick))
    }
    #expect(rig.poll().menu == [.right])
    rig.gamepad(GamepadState(leftStick: [0.3, 0.9]))
    #expect(rig.poll().menu == [.up])
    rig.gamepad(GamepadState())
    rig.gamepad(GamepadState(leftStick: [0.7, 0.68]))
    #expect(rig.poll().menu == [.right])
    rig.gamepad(GamepadState(leftStick: [-0.7, 0]))
    #expect(rig.poll().menu == [.left])
  }

  @Test func escapePausesAndGoesBack() {
    let rig = Rig()
    rig.key(.escape)
    let frame = rig.poll()
    #expect(frame.pause)
    #expect(frame.menu == [.back])
  }

  @Test func focusLossReleasesEverything() {
    let rig = Rig()
    rig.connectKeyboardAndMouse()
    rig.key(.w)
    rig.source.send(.primaryButtonChanged(rig.mouse, isPressed: true), .focusLost)
    #expect(rig.poll() == InputFrame())
    #expect(rig.input.devices.isPlayable)
  }
}
