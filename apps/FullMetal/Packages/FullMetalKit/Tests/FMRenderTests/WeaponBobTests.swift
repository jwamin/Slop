import FMCore
import Testing
import simd

@testable import FMRender

struct WeaponBobTests {
  private let parts = TestScene.makeWorld().scene.models

  /// Walks along -z at `speed` for `seconds`, drawing `rate` frames a second, and returns the
  /// steps. The camera stays put, so that only the bob moves the weapon.
  private func walk(
    _ history: inout FrameHistory, speed: Float, seconds: Double, rate: Int, from start: Double = 0,
    distance: inout Float, isAirborne: Bool = false,
    settings: RenderSettings = RenderSettings(upscaling: .native)
  ) -> [FrameHistory.Step] {
    (1...Int((seconds * Double(rate)).rounded())).map { index in
      distance += speed / Float(rate)
      var snapshot = WorldSnapshot(epoch: 1)
      snapshot.player.position = SIMD3(0, 0, -distance)
      snapshot.player.isAirborne = isAirborne
      let frame = TestScene.makeFrame(
        snapshot: snapshot, time: start + Double(index) / Double(rate), settings: settings)
      return history.advance(frame, parts: parts, aspectRatio: 16 / 9)
    }
  }

  private func started() -> FrameHistory {
    var history = FrameHistory()
    _ = history.advance(
      TestScene.makeFrame(snapshot: WorldSnapshot(epoch: 1)), parts: parts, aspectRatio: 16 / 9)
    return history
  }

  /// How far the weapon is from where it rests, in view space.
  private func sway(_ step: FrameHistory.Step) throws -> SIMD3<Float> {
    let part = try #require(parts[.weapon]?.first)
    let model = try #require(step.instances.last).model
    let placed = step.view * model * part.transform.inverse
    return SIMD3(placed.columns.3.x, placed.columns.3.y, placed.columns.3.z)
  }

  @Test func standingStillLeavesTheWeaponAtRest() throws {
    var history = started()
    var distance: Float = 0
    for step in walk(&history, speed: 0, seconds: 1, rate: 60, distance: &distance) {
      #expect(try simd_length(sway(step)) < 1e-6)
      #expect(step.instances.allSatisfy { $0.model == $0.previousModel })
    }
  }

  @Test func walkingSwaysAndSprintingSwaysMore() throws {
    var reach: [Float] = []
    for speed: Float in [4.5, 7] {
      var history = started()
      var distance: Float = 0
      let steps = walk(&history, speed: speed, seconds: 2, rate: 60, distance: &distance)
      let sways = try steps.map { try sway($0) }
      reach.append(try #require(sways.map { abs($0.x) }.max()))
      #expect(sways.contains { $0.x > 0.005 } && sways.contains { $0.x < -0.005 })
      #expect(sways.contains { $0.y > 0.003 } && sways.contains { $0.y < -0.003 })
      #expect(sways.allSatisfy { simd_length($0) < 0.03 })
    }
    #expect(reach[1] > reach[0] * 1.4, "\(reach)")
  }

  @Test func bobDoesNotDependOnTheFrameRate() throws {
    let ends = try [30, 60, 120].map { rate in
      var history = started()
      var distance: Float = 0
      let steps = walk(&history, speed: 4.5, seconds: 1.3, rate: rate, distance: &distance)
      return try sway(try #require(steps.last))
    }
    #expect(simd_length(ends[0]) > 0.003)
    for end in ends.dropFirst() {
      #expect(simd_distance(end, ends[0]) < 2e-4, "\(ends)")
    }
  }

  @Test func bobFadesWhenStoppingOrFalling() throws {
    for isAirborne in [false, true] {
      var history = started()
      var distance: Float = 0
      _ = walk(&history, speed: 4.5, seconds: 1.1, rate: 60, distance: &distance)
      let after = walk(
        &history, speed: isAirborne ? 4.5 : 0, seconds: 1, rate: 60, from: 1.1,
        distance: &distance, isAirborne: isAirborne)
      #expect(try simd_length(sway(try #require(after.first))) > 0.001)
      #expect(try simd_length(sway(try #require(after.last))) < 1e-6)
    }
  }

  @Test func pauseHoldsTheBobAndARestartClearsIt() throws {
    var history = started()
    var distance: Float = 0
    let steps = walk(&history, speed: 4.5, seconds: 1.1, rate: 60, distance: &distance)
    var snapshot = WorldSnapshot(epoch: 1)
    snapshot.player.position = SIMD3(0, 0, -distance)
    let paused = history.advance(
      TestScene.makeFrame(snapshot: snapshot, time: 1.1), parts: parts, aspectRatio: 16 / 9)
    #expect(try simd_distance(sway(paused), sway(try #require(steps.last))) < 1e-6)
    #expect(try #require(paused.instances.last).model == paused.instances.last?.previousModel)

    snapshot.epoch = 2
    let reset = history.advance(
      TestScene.makeFrame(snapshot: snapshot, time: 1.2), parts: parts, aspectRatio: 16 / 9)
    #expect(try simd_length(sway(reset)) < 1e-6)
  }

  @Test func reducedMotionHasNoBob() throws {
    var history = started()
    var distance: Float = 0
    let steps = walk(
      &history, speed: 7, seconds: 1, rate: 60, distance: &distance,
      settings: RenderSettings(upscaling: .native, reducesMotion: true))
    #expect(try steps.allSatisfy { try simd_length(sway($0)) < 1e-6 })
  }
}
