import FMCore

/// An event and when the game posted it, so that stale sounds are not played late.
struct TimedEvent: Sendable {
  /// An event older than this is dropped, unless it must be heard.
  static let maximumAge = Duration.milliseconds(250)

  var event: GameEvent
  var posted: ContinuousClock.Instant

  /// The player's death and the end of the match are played however late.
  var mustPlay: Bool {
    switch event {
    case .playerDied, .matchWon, .matchLost: true
    default: false
    }
  }

  func isWanted(at now: ContinuousClock.Instant) -> Bool {
    mustPlay || now - posted <= Self.maximumAge
  }
}
