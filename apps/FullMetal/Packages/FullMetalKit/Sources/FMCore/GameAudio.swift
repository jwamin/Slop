/// Sound output, implemented by FMAudio.
@MainActor
public protocol GameAudio: AnyObject {
  /// Silences everything while the game is not playing.
  func setPaused(_ paused: Bool)

  /// Moves the listener and plays the sounds for new events. Call once per rendered frame.
  func update(listener: CameraPose, events: [GameEvent])
}
