import FMCore
import FMShaderTypes
import Testing
import simd

@testable import FMRender

/// A frame's snapshot with enemies standing in a row, each `activity` for `activityTime`.
func blastSnapshot(
  _ positions: [SIMD3<Float>], activity: EnemyActivity = .dying, activityTime: Float = 0.98,
  epoch: UInt32 = 1
) -> WorldSnapshot {
  WorldSnapshot(
    epoch: epoch,
    enemies: positions.enumerated().map { index, position in
      EnemyState(
        id: EntityID(index + 1), position: position, activity: activity,
        activityTime: activityTime)
    })
}

struct ExplosionTests {
  private let models = TestScene.makeWorld().scene.models
  private let position = SIMD3<Float>(1, 0, -5)

  private func step(
    _ history: inout FrameHistory, _ snapshot: WorldSnapshot, time: Double,
    parts: [ModelKind: [MeshInstance]]? = nil, reducesMotion: Bool = false
  ) -> FrameHistory.Step {
    history.advance(
      TestScene.makeFrame(
        snapshot: snapshot, time: time,
        settings: RenderSettings(upscaling: .native, reducesMotion: reducesMotion)),
      parts: parts ?? models, aspectRatio: 16 / 9)
  }

  @Test func aDyingEnemyThatLeavesExplodesWhereItWas() throws {
    var history = FrameHistory()
    #expect(step(&history, blastSnapshot([position]), time: 1).shockwaves.isEmpty)
    let first = step(&history, blastSnapshot([]), time: 1.02)
    let wave = try #require(first.shockwaves.first)
    #expect(first.shockwaves.count == 1 && first.lights.count == 1)
    #expect(wave.center == position + SIMD3(0, Explosions.cellHeight, 0))

    let later = try #require(step(&history, blastSnapshot([]), time: 1.5).shockwaves.first)
    #expect(later.radius > wave.radius && later.strength < wave.strength)
    #expect(later.radius <= Explosions.shockwaveRadius)
    // Paused: nothing moves.
    let held = try #require(step(&history, blastSnapshot([]), time: 1.5).shockwaves.first)
    #expect(held.radius == later.radius)
    let done = step(&history, blastSnapshot([]), time: 2.02)
    #expect(done.shockwaves.isEmpty && done.lights.isEmpty)
  }

  @Test func onlyDyingEnemiesExplodeAndNotAcrossARestart() {
    var history = FrameHistory()
    _ = step(&history, blastSnapshot([position], activity: .chasing), time: 0)
    #expect(step(&history, blastSnapshot([]), time: 0.1).shockwaves.isEmpty)
    _ = step(&history, blastSnapshot([position]), time: 0.2)
    #expect(step(&history, blastSnapshot([], epoch: 2), time: 0.3).shockwaves.isEmpty)
    _ = step(&history, blastSnapshot([position], epoch: 2), time: 0.4)
    #expect(!step(&history, blastSnapshot([], epoch: 2), time: 0.5).shockwaves.isEmpty)
    // A restart ends the blasts still showing.
    #expect(step(&history, blastSnapshot([], epoch: 3), time: 0.6).shockwaves.isEmpty)
  }

  @Test func atMostEightShockwaves() {
    var history = FrameHistory()
    let positions = (0..<11).map { SIMD3<Float>(Float($0) - 5, 0, -8) }
    _ = step(&history, blastSnapshot(positions), time: 0)
    let step = step(&history, blastSnapshot([]), time: 0.02)
    #expect(step.shockwaves.count == Int(FM_MAX_SHOCKWAVES))
    #expect(step.lights.count == 11)
  }

  @Test func theCellGlowsOnlyInItsLastTenthOfASecond() {
    var history = FrameHistory()
    func highlight(_ time: Float, reducesMotion: Bool = false) -> Float {
      step(
        &history, blastSnapshot([position], activityTime: time), time: 0,
        reducesMotion: reducesMotion
      ).instances[0].highlight
    }
    #expect(highlight(0.5) == 0)
    #expect(highlight(0.95) > 1.4)
    #expect(highlight(1) == 2)
    #expect(highlight(1, reducesMotion: true) < 1.5)
  }

  @Test func debrisFliesFallsAndGoes() throws {
    var parts = models
    parts[.debris] = [try #require(models[.impact]?.first)]
    var history = FrameHistory()
    let alive = step(&history, blastSnapshot([position]), time: 0, parts: parts).instances.count
    let first = step(&history, blastSnapshot([]), time: 0.02, parts: parts)
    // The robot's parts give way to the fragments.
    #expect(
      first.instances.count == alive - (parts[.enemy]?.count ?? 0) + Explosions.fragmentCount)
    let fragments = 0..<Explosions.fragmentCount
    let later = step(&history, blastSnapshot([]), time: 0.1, parts: parts)
    for index in fragments {
      #expect(later.instances[index].previousModel == first.instances[index].model)
    }
    let landed = step(&history, blastSnapshot([]), time: 1.4, parts: parts)
    for index in fragments {
      let height = landed.instances[index].model.columns.3.y
      #expect(height > 0 && height < 2.5)
    }
    let gone = step(&history, blastSnapshot([]), time: 1.7, parts: parts)
    #expect(gone.instances.count == first.instances.count - Explosions.fragmentCount)
  }

  @Test func aSceneWithoutDebrisDrawsNone() {
    var history = FrameHistory()
    _ = step(&history, blastSnapshot([position]), time: 0)
    let step = step(&history, blastSnapshot([]), time: 0.02)
    #expect(step.instances.count == models[.weapon]?.count)
  }

  @Test func reducedMotionHasASofterLightAndNoShockwave() throws {
    var lights: [Float] = []
    for reducesMotion in [false, true] {
      var history = FrameHistory()
      _ = step(&history, blastSnapshot([position]), time: 0, reducesMotion: reducesMotion)
      let blast = step(&history, blastSnapshot([]), time: 0.02, reducesMotion: reducesMotion)
      #expect(blast.shockwaves.isEmpty == reducesMotion)
      lights.append(try #require(blast.lights.first).intensity)
    }
    #expect(lights[1] < lights[0] / 2)
  }
}
