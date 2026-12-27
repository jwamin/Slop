import AVFAudio
import FMCore
import Foundation
import Synchronization
import Testing

@testable import FMAudio

private let listener = CameraPose(position: SIMD3(0, 1.65, 0))

private func level(surfPoints: [SIMD3<Float>] = []) -> LevelData {
  LevelData(
    terrain: Heightfield(
      origin: .zero, cellSize: 1, columns: 2, rows: 2, heights: [0, 0, 0, 0]),
    waterLevel: 0, playerSpawn: SpawnPoint(position: .zero), surfPoints: surfPoints)
}

private let offline: @Sendable (AVAudioEngine) throws -> Void = { engine in
  let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
  try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4_096)
}

/// Game audio rendering offline, so no test touches audio hardware.
@MainActor
private struct Harness {
  let audio: SynthGameAudio

  init(
    surfPoints: [SIMD3<Float>] = [],
    engineStart: @escaping @Sendable (AVAudioEngine) throws -> Void = { try $0.start() }
  ) throws {
    audio = SynthGameAudio(
      level: level(surfPoints: surfPoints), engineSetup: offline, engineStart: engineStart)
    try #require(try read { $0.isGraphBuilt })
  }

  /// Reads or drives the playback once the background work so far is done.
  func read<Result: Sendable>(
    _ body: @Sendable (AudioPlayback) throws -> Result
  ) throws -> Result {
    try #require(try audio.withPlayback(body))
  }

  var isRunning: Bool {
    get throws { try read { $0.engine.isRunning } }
  }

  var busyFlatVoices: Int {
    get throws { try read { $0.flatVoices.busyCount(at: $0.currentTime) } }
  }

  var surfAssignments: Set<Int> {
    get throws { try read { Set($0.surfAssignments.compactMap { $0 }) } }
  }

  func stopEngine() throws {
    try read { $0.engine.stop() }
  }

  /// The left and right channels of the next `seconds`.
  func render(_ seconds: Double) throws -> (left: [Float], right: [Float]) {
    try read { playback in
      let engine = playback.engine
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
}

private func peak(_ samples: [Float]) -> Float {
  samples.reduce(0) { max($0, abs($1)) }
}

private func energy(_ samples: [Float]) -> Float {
  samples.reduce(0) { $0 + $1 * $1 }
}

@MainActor
@Test(arguments: [
  GameEvent.shotFired(position: .zero), .enemyExploded(id: 1, position: SIMD3(0, 1, -5)),
  .enemyDestroyed(id: 1, position: SIMD3(0, 1, -5)),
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
  let world = try harness.read { $0.worldVoices.busyCount(at: $0.currentTime) }
  #expect(world == SynthGameAudio.worldVoiceCount)
  #expect(try harness.busyFlatVoices == SynthGameAudio.flatVoiceCount)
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
  #expect(try harness.surfAssignments == [0, 1, 2, 3])
  _ = try harness.render(SoundSynthesizer.surfDuration)
  let later = try harness.render(3)
  #expect(peak(later.left) > 0.005)

  harness.audio.update(listener: CameraPose(position: SIMD3(35, 1.65, 0)), events: [])
  #expect(try harness.surfAssignments == [4, 5, 6, 7])
}

@MainActor
@Test func pauseSilencesAndResumeContinues() throws {
  let harness = try Harness(surfPoints: [SIMD3(0, 0, -3)])
  harness.audio.update(listener: listener, events: [])
  #expect(peak(try harness.render(2).left) > 0.005)

  harness.audio.setPaused(true)
  #expect(try !harness.isRunning)
  harness.audio.update(listener: listener, events: [.matchWon])
  #expect(try !harness.isRunning)
  #expect(try harness.busyFlatVoices == 0)

  harness.audio.setPaused(false)
  #expect(try harness.isRunning)
  #expect(peak(try harness.render(1).left) > 0.005)
}

@MainActor
@Test func pausedSoundContinuesOnResume() throws {
  let harness = try Harness()
  harness.audio.update(listener: listener, events: [.matchWon])
  _ = try harness.render(0.3)
  harness.audio.setPaused(true)
  #expect(try !harness.isRunning)
  harness.audio.setPaused(false)
  #expect(try harness.isRunning)
  #expect(peak(try harness.render(0.4).left) > 0.02)
}

@MainActor
@Test func stoppedEngineRestartsWithSurfAndSounds() throws {
  let harness = try Harness(surfPoints: [SIMD3(0, 0, -3)])
  harness.audio.update(listener: listener, events: [])
  _ = try harness.render(1)

  try harness.stopEngine()
  harness.audio.update(listener: listener, events: [.matchWon])
  #expect(try harness.isRunning)
  #expect(try harness.busyFlatVoices == 1)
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
  try harness.stopEngine()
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
    return try harness.surfAssignments
  }
  #expect(try assigned(listenerX: 0) == [0, 1, 2, 3])
  // Point 4 is now slightly nearer than point 0, but not clearly.
  #expect(try assigned(listenerX: 10.5) == [0, 1, 2, 3])
  #expect(try assigned(listenerX: 12) == [1, 2, 3, 4])
  // Back across the boundary by a little: no switch back.
  #expect(try assigned(listenerX: 9.5) == [1, 2, 3, 4])
}

/// An engine start that blocks until released, as CoreAudio can.
private final class Stall: Sendable {
  let entered = DispatchSemaphore(value: 0)
  private let gate = DispatchSemaphore(value: 0)
  private let isArmed: Mutex<Bool>

  init(armed: Bool) {
    isArmed = Mutex(armed)
  }

  func arm() {
    isArmed.withLock { $0 = true }
  }

  func release() {
    gate.signal()
  }

  func start(_ engine: AVAudioEngine) throws {
    if isArmed.withLock({ $0 }) {
      isArmed.withLock { $0 = false }
      entered.signal()
      // Bounded, so that a caller that does block fails the test instead of hanging it.
      _ = gate.wait(timeout: .now() + 30)
    }
    try engine.start()
  }
}

/// How long a second of frames and a pause take to post.
@MainActor
private func timeToPost(to audio: SynthGameAudio) -> Duration {
  ContinuousClock().measure {
    for _ in 0..<120 {
      audio.update(listener: listener, events: [.shotFired(position: .zero)])
    }
    audio.setPaused(true)
    audio.setPaused(false)
  }
}

@MainActor
@Test func stalledStartBlocksNeitherInitNorUpdate() throws {
  let stall = Stall(armed: true)
  var created: SynthGameAudio?
  let initTime = ContinuousClock().measure {
    created = SynthGameAudio(level: level(), engineSetup: offline) { try stall.start($0) }
  }
  let audio = try #require(created)
  #expect(initTime < .seconds(0.5))
  try #require(stall.entered.wait(timeout: .now() + 20) == .success)
  #expect(timeToPost(to: audio) < .seconds(5))

  // Long enough for everything posted so far to be stale.
  Thread.sleep(forTimeInterval: 0.4)
  stall.release()
  let busy = try audio.withPlayback { $0.flatVoices.busyCount(at: $0.currentTime) }
  #expect(busy == 0)
  #expect(try audio.withPlayback { $0.engine.isRunning } == true)
}

@MainActor
@Test func stalledRestartDropsStaleSoundsButNotTheMatchEnd() throws {
  let stall = Stall(armed: false)
  let harness = try Harness { try stall.start($0) }
  try harness.stopEngine()
  stall.arm()
  // The event that triggers the restart is itself stale by the time it finishes.
  harness.audio.update(listener: listener, events: [.shotFired(position: .zero)])
  try #require(stall.entered.wait(timeout: .now() + 20) == .success)
  harness.audio.update(listener: listener, events: [.matchWon])
  #expect(timeToPost(to: harness.audio) < .seconds(5))

  Thread.sleep(forTimeInterval: 0.4)
  stall.release()
  #expect(try harness.isRunning)
  #expect(try harness.busyFlatVoices == 1)
  harness.audio.update(listener: listener, events: [.shotFired(position: .zero)])
  #expect(try harness.busyFlatVoices == 2)
}

@MainActor
@Test func pauseDuringStalledStartHoldsUntilResume() throws {
  let stall = Stall(armed: true)
  let audio = SynthGameAudio(level: level(), engineSetup: offline) { try stall.start($0) }
  try #require(stall.entered.wait(timeout: .now() + 20) == .success)
  audio.update(listener: listener, events: [.shotFired(position: .zero), .matchWon])
  audio.setPaused(true)
  Thread.sleep(forTimeInterval: 0.4)
  stall.release()
  #expect(try audio.withPlayback { $0.engine.isRunning } == false)
  // Only the match end is still wanted.
  #expect(try audio.withPlayback { $0.flatVoices.busyCount(at: $0.currentTime) } == 1)

  audio.setPaused(false)
  #expect(try audio.withPlayback { $0.engine.isRunning } == true)
  let loudest = try audio.withPlayback { playback in
    let buffer = try #require(
      AVAudioPCMBuffer(pcmFormat: playback.engine.manualRenderingFormat, frameCapacity: 4_096))
    var loudest: Float = 0
    for _ in 0..<4 {
      try #require(try playback.engine.renderOffline(4_096, to: buffer) == .success)
      let channel = try #require(buffer.floatChannelData?[0])
      loudest = max(loudest, peak(Array(UnsafeBufferPointer(start: channel, count: 4_096))))
    }
    return loudest
  }
  #expect(try #require(loudest) > 0.02)
}

@MainActor
@Test func resumeEventAndPauseInOneDeliveryPlaysTheEvent() throws {
  let harness = try Harness()
  harness.audio.setPaused(true)
  #expect(try !harness.isRunning)

  harness.audio.renderer.queue.suspend()
  harness.audio.setPaused(false)
  harness.audio.update(listener: listener, events: [.shotFired(position: .zero)])
  harness.audio.setPaused(true)
  harness.audio.renderer.queue.resume()

  #expect(try harness.busyFlatVoices == 1)
  #expect(try !harness.isRunning)
}
