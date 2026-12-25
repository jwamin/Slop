import AVFAudio
import FMCore
import Testing

@testable import FMAudio

private let listener = CameraPose(position: SIMD3(0, 1.65, 0))

private func level(surfPoints: [SIMD3<Float>] = []) -> LevelData {
  LevelData(
    terrain: Heightfield(
      origin: .zero, cellSize: 1, columns: 2, rows: 2, heights: [0, 0, 0, 0]),
    waterLevel: 0, playerSpawn: SpawnPoint(position: .zero), surfPoints: surfPoints)
}

/// Game audio rendering offline, so no test touches audio hardware.
@MainActor
private struct Harness {
  let audio: SynthGameAudio
  let engine: AVAudioEngine

  init(surfPoints: [SIMD3<Float>] = []) throws {
    var captured: AVAudioEngine?
    audio = try SynthGameAudio(level: level(surfPoints: surfPoints)) { engine in
      let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
      try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
      captured = engine
    }
    engine = try #require(captured)
  }

  /// The left and right channels of the next `seconds`.
  func render(_ seconds: Double) throws -> (left: [Float], right: [Float]) {
    let buffer = try #require(
      AVAudioPCMBuffer(pcmFormat: engine.manualRenderingFormat, frameCapacity: 4_096))
    var left: [Float] = []
    var right: [Float] = []
    var remaining = Int(seconds * 48_000)
    while remaining > 0 {
      let status = try engine.renderOffline(AVAudioFrameCount(min(remaining, 4_096)), to: buffer)
      try #require(status == .success)
      let channels = try #require(buffer.floatChannelData)
      left += UnsafeBufferPointer(start: channels[0], count: Int(buffer.frameLength))
      right += UnsafeBufferPointer(start: channels[1], count: Int(buffer.frameLength))
      remaining -= Int(buffer.frameLength)
    }
    return (left, right)
  }
}

private func peak(_ samples: [Float]) -> Float {
  samples.reduce(0) { max($0, abs($1)) }
}

private func energy(_ samples: [Float]) -> Float {
  samples.reduce(0) { $0 + $1 * $1 }
}

@MainActor
@Test(arguments: [
  GameEvent.shotFired(position: .zero), .enemyDestroyed(id: 1, position: SIMD3(0, 1, -5)),
])
func eventRendersAudibly(event: GameEvent) throws {
  let harness = try Harness()
  harness.audio.update(listener: listener, events: [event])
  let output = try harness.render(0.5)
  let samples = output.left + output.right
  #expect(samples.allSatisfy { $0.isFinite })
  #expect(peak(samples) > 0.02)
  #expect(peak(samples) <= 1)
}

@MainActor
@Test func soundComesFromItsSide() throws {
  let harness = try Harness()
  harness.audio.update(
    listener: listener, events: [.enemyDestroyed(id: 1, position: SIMD3(6, 1.65, 0))])
  let output = try harness.render(0.5)
  #expect(energy(output.right) > energy(output.left) * 1.2)
}

@MainActor
@Test func crowdedFrameStaysWithinVoicesAndUnclipped() throws {
  let harness = try Harness(surfPoints: [SIMD3(1, 0, 0), SIMD3(-1, 0, 0)])
  let events = (0..<40).flatMap { index -> [GameEvent] in
    [
      .enemyDestroyed(id: EntityID(index), position: SIMD3(0, 1.65, -1)),
      .shotFired(position: .zero),
    ]
  }
  harness.audio.update(listener: listener, events: events)
  let time = harness.audio.currentTime
  #expect(harness.audio.worldVoices.busyCount(at: time) == SynthGameAudio.worldVoiceCount)
  #expect(harness.audio.flatVoices.busyCount(at: time) == SynthGameAudio.flatVoiceCount)
  let output = try harness.render(1)
  let samples = output.left + output.right
  #expect(samples.allSatisfy { $0.isFinite })
  #expect(peak(samples) <= 1)
}

@MainActor
@Test func surfPlaysAtTheNearestPointsAndKeepsPlaying() throws {
  let points = (0..<8).map { SIMD3<Float>(Float($0) * 5, 0, -3) }
  let harness = try Harness(surfPoints: points)
  harness.audio.update(listener: listener, events: [])
  #expect(Set(harness.audio.surfAssignments.compactMap { $0 }) == [0, 1, 2, 3])
  _ = try harness.render(SoundSynthesizer.surfDuration)
  let later = try harness.render(3)
  #expect(peak(later.left) > 0.005)

  harness.audio.update(listener: CameraPose(position: SIMD3(35, 1.65, 0)), events: [])
  #expect(Set(harness.audio.surfAssignments.compactMap { $0 }) == [4, 5, 6, 7])
}

@MainActor
@Test func pauseSilencesAndResumeContinues() throws {
  let harness = try Harness(surfPoints: [SIMD3(0, 0, -3)])
  harness.audio.update(listener: listener, events: [])
  #expect(peak(try harness.render(2).left) > 0.005)

  harness.audio.setPaused(true)
  #expect(!harness.engine.isRunning)
  harness.audio.update(listener: listener, events: [.matchWon])
  #expect(!harness.engine.isRunning)
  #expect(harness.audio.flatVoices.busyCount(at: harness.audio.currentTime) == 0)

  harness.audio.setPaused(false)
  #expect(harness.engine.isRunning)
  #expect(peak(try harness.render(1).left) > 0.005)
}

@MainActor
@Test func pausedSoundContinuesOnResume() throws {
  let harness = try Harness()
  harness.audio.update(listener: listener, events: [.matchWon])
  _ = try harness.render(0.3)
  harness.audio.setPaused(true)
  harness.audio.setPaused(false)
  #expect(peak(try harness.render(0.4).left) > 0.02)
}

@MainActor
@Test func stoppedEngineRestartsWithSurfAndSounds() throws {
  let harness = try Harness(surfPoints: [SIMD3(0, 0, -3)])
  harness.audio.update(listener: listener, events: [])
  _ = try harness.render(1)

  harness.engine.stop()
  harness.audio.update(listener: listener, events: [.matchWon])
  #expect(harness.engine.isRunning)
  #expect(harness.audio.flatVoices.busyCount(at: harness.audio.currentTime) == 1)
  #expect(peak(try harness.render(0.5).left) > 0.02)
  _ = try harness.render(2)
  #expect(peak(try harness.render(1).left) > 0.005)
}

@MainActor
@Test func stopWhilePausedKeepsSurf() throws {
  let harness = try Harness(surfPoints: [SIMD3(0, 0, -3)])
  harness.audio.update(listener: listener, events: [])
  _ = try harness.render(1)
  harness.audio.setPaused(true)
  harness.engine.stop()
  harness.audio.setPaused(false)
  harness.audio.update(listener: listener, events: [])
  #expect(peak(try harness.render(2).left) > 0.005)
}

@MainActor
@Test func surfVoiceMovesOnlyToAClearlyNearerPoint() throws {
  // Four points at the listener's side and a fifth further along +x.
  let points = [0, 0.1, 0.2, 0.3, 20].map { SIMD3<Float>($0, 1.65, 0) }
  let harness = try Harness(surfPoints: points)
  func assigned(listenerX: Float) throws -> Set<Int> {
    let pose = CameraPose(position: SIMD3(listenerX, 1.65, 0))
    harness.audio.update(listener: pose, events: [])
    _ = try harness.render(0.1)
    return Set(harness.audio.surfAssignments.compactMap { $0 })
  }
  #expect(try assigned(listenerX: 0) == [0, 1, 2, 3])
  // Point 4 is now slightly nearer than point 0, but not clearly.
  #expect(try assigned(listenerX: 10.5) == [0, 1, 2, 3])
  #expect(try assigned(listenerX: 12) == [1, 2, 3, 4])
  // Back across the boundary by a little: no switch back.
  #expect(try assigned(listenerX: 9.5) == [1, 2, 3, 4])
}
