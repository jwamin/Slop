import FMCore
import FMShaderTypes
import Testing
import simd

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

  @Test func normalsFollowTheTriangles() {
    #expect(field.normal(x: 10.5, z: 20.5) == SIMD3(0, 1, 0))
    let slope = field.normal(x: 11.8, z: 21.8)
    #expect(slope.x < 0 && slope.z < 0 && slope.y > 0)
    #expect(abs(simd_dot(slope, SIMD3(-2, 1, -2) / 3) - 1) < 1e-5)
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
    pending.merge(InputFrame(move: SIMD2(0, 1), look: SIMD2(1, 2), fireHeld: true))
    #expect(pending.look == SIMD2(2, 2))
    #expect(pending.reload && pending.fire)
    pending.consumeTransients()
    #expect(pending.look == .zero && !pending.reload)
    #expect(pending.move == SIMD2(0, 1) && pending.fire)
  }

  @Test func shortPressFiresOnceThenReleases() {
    var pending = InputFrame(fireHeld: false, firePressed: true)
    pending.merge(InputFrame())
    #expect(pending.fire)
    pending.consumeTransients()
    #expect(!pending.fire)
  }

  @Test func heldFireStaysUntilReleased() {
    var pending = InputFrame(fireHeld: true, firePressed: true, sprint: true)
    pending.consumeTransients()
    #expect(pending.fire && pending.sprint)
    pending.merge(InputFrame())
    #expect(!pending.fire && !pending.sprint)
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

struct ActiveSchemeTests {
  private func playing(_ devices: InputDevices) -> AppState {
    var state = AppState(isSupported: true, devices: devices)
    _ = state.handle(.menu(.start))
    return state
  }

  private let all = InputDevices(hasGamepad: true, hasKeyboard: true, hasMouse: true)

  @Test func losingThePadInUsePausesDespiteKeyboardAndMouse() {
    var state = playing(all)
    _ = state.handle(
      .devicesChanged(
        InputDevices(hasKeyboard: true, hasMouse: true, activeScheme: .keyboardMouse)))
    #expect(state.screen == .paused)
    _ = state.handle(.menu(.resume))
    #expect(state.screen == .playing)
  }

  @Test func losingKeyboardOrMouseInUsePausesDespitePad() {
    var devices = all
    devices.activeScheme = .keyboardMouse
    for lost in [\InputDevices.hasKeyboard, \InputDevices.hasMouse] {
      var state = playing(devices)
      var after = devices
      after[keyPath: lost] = false
      _ = state.handle(.devicesChanged(after))
      #expect(state.screen == .paused)
    }
  }

  @Test func losingUnusedDevicesDoesNotPause() {
    var state = playing(all)
    _ = state.handle(.devicesChanged(InputDevices(hasGamepad: true)))
    #expect(state.screen == .playing)
    _ = state.handle(.pointerLockLost)
    #expect(state.screen == .playing)
  }

  @Test func losingThePointerLockPausesMouseLook() {
    var devices = all
    devices.activeScheme = .keyboardMouse
    var state = playing(devices)
    _ = state.handle(.pointerLockLost)
    #expect(state.screen == .paused)
  }
}

struct JitterTests {
  @Test func jitterMovesTheImageAgainstTheSampleOffset() {
    let matrix = simd_float4x4.projectionJitter(
      pixels: SIMD2(0.5, 0.25), renderSize: SIMD2(100, 50))
    let clip = matrix * SIMD4(0, 0, 0, 2)
    // Image moves 0.5 px left and 0.25 px up (NDC y is up).
    #expect(abs(clip.x / clip.w - -0.01) < 1e-7)
    #expect(abs(clip.y / clip.w - 0.01) < 1e-7)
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

struct RoundTwoContractTests {
  @Test func activityTimeInterpolatesWithinOneActivity() {
    func snapshot(_ activity: EnemyActivity, _ time: Float) -> WorldSnapshot {
      WorldSnapshot(
        enemies: [EnemyState(id: 1, position: .zero, activity: activity, activityTime: time)])
    }
    let same = snapshot(.dying, 0.5).interpolated(from: snapshot(.dying, 0.25), alpha: 0.5)
    #expect(same.enemies[0].activityTime == 0.375)
    let changed = snapshot(.dying, 0).interpolated(from: snapshot(.chasing, 2), alpha: 0.5)
    #expect(changed.enemies[0].activityTime == 0)
    let restarted = snapshot(.attacking, 0).interpolated(from: snapshot(.attacking, 2), alpha: 0.5)
    #expect(restarted.enemies[0].activityTime == 0)
  }

  @Test func airborneComesFromTheLaterSnapshot() {
    var later = WorldSnapshot()
    later.player.isAirborne = true
    #expect(later.interpolated(from: WorldSnapshot(), alpha: 0).player.isAirborne)
  }

  @Test func defaultsKeepRoundOneBehaviour() {
    #expect(!RenderSettings().reducesMotion)
    #expect(!PlayerState().isAirborne)
    #expect(Conventions.enemyDyingDuration == 1)
    let terrain = Heightfield(
      origin: .zero, cellSize: 1, columns: 2, rows: 2, heights: [0, 0, 0, 0])
    #expect(
      LevelData(terrain: terrain, waterLevel: -1, playerSpawn: SpawnPoint(position: .zero))
        .slabs.isEmpty)
  }

  @Test func shockwaveListKeepsAtMostEight() {
    let waves = (0..<12).map {
      FMShockwave(center: .zero, radius: Float($0), width: 1, strength: 1)
    }
    let list = FMShockwaveList(waves)
    #expect(FM_MAX_SHOCKWAVES == 8)
    #expect(list.count == 8)
    #expect(list.waves.7.radius == 7)
    #expect(FMShockwaveList([]).count == 0)
  }
}
