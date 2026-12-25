#if DEBUG
  import FMCore
  import simd

  /// A stand-in gamepad for unattended runs and tests. It never touches the pointer.
  final class ScriptedInput: InputSource {
    private(set) var devices = InputDevices(hasGamepad: true)
    var onDevicesChanged: ((InputDevices) -> Void)?
    private(set) var pointerLock = PointerLock.released
    var onPointerLockChanged: ((PointerLock) -> Void)?

    /// Makes each frame's input, given the frame's duration.
    var script: (Double) -> InputFrame = { _ in InputFrame() }

    func poll(deltaTime: Double) -> InputFrame {
      script(deltaTime)
    }

    func setPointerCaptured(_ captured: Bool) {
      pointerLock = captured ? .locked : .released
    }

    func setDevices(_ new: InputDevices) {
      devices = new
      onDevicesChanged?(new)
    }
  }

  /// Plays a match: turns to the nearest enemy and shoots, without moving.
  enum ScriptedPlayer {
    private static let turnRate: Float = 6
    private static let aimTolerance: Float = 0.02

    static func input(
      snapshot: WorldSnapshot, camera: CameraPose, deltaTime: Double
    ) -> InputFrame {
      let eye = snapshot.player.eyePosition
      let targets = snapshot.enemies.filter { $0.activity != .dying }
      guard
        let target = targets.min(by: {
          simd_distance_squared($0.position, eye) < simd_distance_squared($1.position, eye)
        })
      else { return InputFrame() }
      let offset = target.position + SIMD3(0, 1.2, 0) - eye
      let yaw = wrapAngle(Look.yaw(facing: offset) - camera.yaw)
      let pitch = atan2(offset.y, simd_length(SIMD2(offset.x, offset.z))) - camera.pitch
      let limit = turnRate * Float(deltaTime)
      let look = SIMD2(min(max(yaw, -limit), limit), min(max(pitch, -limit), limit))
      return InputFrame(look: look, fireHeld: abs(yaw) < aimTolerance)
    }
  }
#endif
