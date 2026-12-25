/// Sound output, implemented by FMAudio.
///
/// In M1 all enemy and weapon sounds are one-shots at the event's position; they do not
/// follow a moving enemy. The only continuous sound is surf at `LevelData.surfPoints`.
@MainActor
public protocol GameAudio: AnyObject {
  /// Silences everything while the game is not playing.
  func setPaused(_ paused: Bool)

  /// Moves the listener and plays the sounds for new events. Call once per rendered frame.
  func update(listener: CameraPose, events: [GameEvent])
}
