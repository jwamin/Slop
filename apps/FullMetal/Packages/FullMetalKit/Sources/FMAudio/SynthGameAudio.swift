import AVFAudio
import FMCore

/// The game's sound: synthesised one-shots and looping surf, spatialised with AVAudioEngine.
///
/// Weapon, reload, death and announcement sounds play centred; the rest are placed in the
/// world. No call here waits for the audio system: the sounds are made and the output started
/// in the background, and the game is silent until that finishes. Sounds that could not be
/// played within a quarter of a second are dropped, except for death and the match's end. If the output cannot start,
/// the game stays silent and it is retried later. On iOS this configures the shared audio
/// session as ambient. Only audio output is used, never input.
@MainActor
public final class SynthGameAudio: GameAudio {
  static let worldVoiceCount = AudioPlayback.worldVoiceCount
  static let flatVoiceCount = AudioPlayback.flatVoiceCount

  let renderer = AudioRenderer()
  private let mailbox = AudioMailbox()

  /// Begins creating the sounds and starting the audio output, and returns at once.
  ///
  /// - Parameter level: The level whose `surfPoints` carry the sound of the sea.
  public convenience init(level: LevelData) {
    self.init(level: level, engineSetup: { _ in })
  }

  /// `engineSetup` and `engineStart` run in the background. Tests use them to select offline
  /// rendering and to stall the start.
  init(
    level: LevelData,
    engineSetup: @escaping @Sendable (AVAudioEngine) throws -> Void,
    engineStart: @escaping @Sendable (AVAudioEngine) throws -> Void = { try $0.start() }
  ) {
    renderer.queue.async { [renderer] in
      renderer.assumeIsolated {
        $0.playback = AudioPlayback(
          level: level, engineSetup: engineSetup, engineStart: engineStart)
      }
    }
  }

  deinit {
    // Tearing down the engine can block too.
    renderer.queue.async { [renderer] in
      renderer.assumeIsolated { $0.playback = nil }
    }
  }

  // MARK: - GameAudio

  public func setPaused(_ paused: Bool) {
    if mailbox.post(paused: paused) {
      scheduleDelivery()
    }
  }

  public func update(listener: CameraPose, events: [GameEvent]) {
    if mailbox.post(listener: listener, events: events) {
      scheduleDelivery()
    }
  }

  // MARK: - Delivery

  private func scheduleDelivery() {
    renderer.queue.async { [renderer, mailbox] in
      renderer.assumeIsolated { $0.deliver(mailbox.take()) }
    }
  }

  /// Waits for the background work so far, then reads or drives the playback. It blocks, so it
  /// is only for tests.
  func withPlayback<Result: Sendable>(
    _ body: @Sendable (AudioPlayback) throws -> Result
  ) throws -> Result? {
    try renderer.queue.sync {
      try renderer.assumeIsolated { try $0.playback.map(body) }
    }
  }
}
