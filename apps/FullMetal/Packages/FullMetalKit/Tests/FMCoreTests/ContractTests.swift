import FMCore
import FMShaderTypes
import Testing

struct HeightfieldTests {
  // A single cell with one raised corner, so the two triangles differ.
  private let field = Heightfield(
    origin: SIMD2(10, 20), cellSize: 2, columns: 2, rows: 2, heights: [0, 0, 0, 4])

  @Test func heightFollowsTheTriangleSplit() {
    #expect(field.height(x: 10.5, z: 20.5) == 0)
    #expect(field.height(x: 11, z: 21) == 0)
    #expect(field.height(x: 12, z: 22) == 4)
    #expect(field.height(x: 11.5, z: 21.5) == 2)
    #expect(field.height(x: 100, z: 100) == 4)
    #expect(field.height(x: -100, z: -100) == 0)
  }

  @Test func trianglesFaceUp() {
    let indices = field.triangleIndices()
    #expect(indices == [0, 2, 1, 1, 2, 3])
    for start in stride(from: 0, to: indices.count, by: 3) {
      let p = (start..<start + 3).map {
        field.position(column: Int(indices[$0]) % 2, row: Int(indices[$0]) / 2)
      }
      let a = p[1] - p[0]
      let b = p[2] - p[0]
      #expect(a.z * b.x - a.x * b.z > 0)
    }
  }
}

struct InputTests {
  @Test func playableNeedsGamepadOrKeyboardAndMouse() {
    for gamepad in [false, true] {
      for keyboard in [false, true] {
        for mouse in [false, true] {
          let devices = InputDevices(hasGamepad: gamepad, hasKeyboard: keyboard, hasMouse: mouse)
          #expect(devices.isPlayable == (gamepad || (keyboard && mouse)))
          #expect(devices.missing.isEmpty == devices.isPlayable)
        }
      }
    }
  }

  @Test func mergedLookIsUsedOnce() {
    var pending = InputFrame(look: SIMD2(1, 0), reload: true)
    pending.merge(InputFrame(move: SIMD2(0, 1), look: SIMD2(1, 2), fire: true))
    #expect(pending.look == SIMD2(2, 2))
    #expect(pending.reload && pending.fire)
    pending.consumeTransients()
    #expect(pending.look == .zero && !pending.reload)
    #expect(pending.move == SIMD2(0, 1) && pending.fire)
  }
}

struct AppStateTests {
  private let pad = InputDevices(hasGamepad: true)

  @Test func unsupportedNeverLeaves() {
    var state = AppState(isSupported: false)
    #expect(state.handle(.devicesChanged(pad)) == nil)
    #expect(state.screen == .unsupported)
  }

  @Test func playPauseOnDisconnectAndResume() {
    var state = AppState(isSupported: true)
    #expect(state.screen == .connectInput)
    #expect(state.handle(.menu(.start)) == nil)
    _ = state.handle(.devicesChanged(pad))
    #expect(state.screen == .title)
    #expect(state.handle(.menu(.start)) == .startNewMatch)
    _ = state.handle(.devicesChanged(InputDevices()))
    #expect(state.screen == .paused)
    _ = state.handle(.menu(.resume))
    #expect(state.screen == .paused)
    _ = state.handle(.devicesChanged(pad))
    _ = state.handle(.menu(.resume))
    #expect(state.screen == .playing)
    _ = state.handle(.matchEnded(won: true))
    #expect(state.screen == .ended(won: true))
    #expect(state.handle(.menu(.restart)) == .startNewMatch)
    _ = state.handle(.focusLost)
    _ = state.handle(.menu(.quitToTitle))
    #expect(state.screen == .title)
  }
}

struct SnapshotTests {
  @Test func interpolationMatchesEntitiesByID() {
    var previous = WorldSnapshot(enemies: [EnemyState(id: 1, position: SIMD3(0, 0, 0))])
    let current = WorldSnapshot(
      tick: 1,
      enemies: [
        EnemyState(id: 2, position: SIMD3(8, 0, 0)), EnemyState(id: 1, position: SIMD3(2, 0, 0)),
      ])
    let middle = current.interpolated(from: previous, alpha: 0.5)
    #expect(middle.enemies.map(\.position.x) == [8, 1])
    previous.epoch = 9
    #expect(current.interpolated(from: previous, alpha: 0.5) == current)
  }

  @Test func damageAngleIsRelativeToTheView() {
    var snapshot = WorldSnapshot()
    snapshot.player.damageSource = SIMD3(-1, 0, 0)
    #expect(abs(HUDState(snapshot: snapshot).damageAngle - .pi / 2) < 1e-5)
  }

  @Test func waterParametersKeepAtMostFourWaves() {
    let wave = FMWave(direction: SIMD2(0, 1), amplitude: 1, wavelength: 2, speed: 3, steepness: 0)
    let water = FMWaterParameters(
      waves: Array(repeating: wave, count: 9), shallowColor: .zero, deepColor: .zero,
      foamColor: .zero, absorptionDepth: 1, foamDepth: 1, wetSandHeight: 1)
    #expect(water.waveCount == 4)
    #expect(water.waves.3.speed == 3)
  }

  @Test func tiersComeFromCapabilities() {
    #expect(RenderCapabilities().tier == .unsupported)
    #expect(RenderCapabilities(metal4: true).tier == .baseline)
    #expect(RenderCapabilities(metal4: true, apple9: true, raytracing: true).tier == .full)
  }
}
