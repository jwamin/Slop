import FMCore
import Foundation
import Synchronization

/// Owns the playback on a serial queue of its own, so that a stalled CoreAudio call blocks that
/// queue and neither the main thread nor the cooperative pool.
actor AudioRenderer {
  nonisolated let queue = DispatchSerialQueue(label: "FMAudio.renderer", qos: .userInitiated)
  var playback: AudioPlayback?

  nonisolated var unownedExecutor: UnownedSerialExecutor {
    queue.asUnownedSerialExecutor()
  }

  func deliver(_ delivery: AudioMailbox.Delivery) {
    guard let playback else { return }
    playback.enqueue(delivery.events)
    // A resume followed by another pause still has to play what came between them.
    if !delivery.isPaused || (delivery.didResume && delivery.listener != nil) {
      playback.setPaused(false)
    }
    if let listener = delivery.listener {
      playback.update(listener: listener)
    }
    if delivery.isPaused {
      playback.setPaused(true)
    }
  }
}

/// What the game has asked for since the renderer last looked.
///
/// At most one delivery is ever queued, so a stalled renderer does not collect work.
final class AudioMailbox: Sendable {
  struct Delivery: Sendable {
    var isPaused = false
    /// True if a pause was lifted since the last delivery.
    var didResume = false
    /// The latest listener, or `nil` if there was no update.
    var listener: CameraPose?
    var events: [TimedEvent] = []
  }

  private struct State {
    var next = Delivery()
    var isScheduled = false
  }

  /// The most droppable events kept for one delivery; the oldest are dropped first.
  static let eventLimit = 64

  private let state = Mutex(State())

  /// Returns true if the caller must schedule a delivery.
  func post(paused: Bool) -> Bool {
    state.withLock { state in
      if state.next.isPaused && !paused {
        state.next.didResume = true
      }
      state.next.isPaused = paused
      return Self.schedule(&state)
    }
  }

  /// Returns true if the caller must schedule a delivery. While paused, only events that
  /// must play are kept, for the delivery that follows the resume.
  func post(listener: CameraPose, events: [GameEvent]) -> Bool {
    let now = ContinuousClock.now
    let timed = events.map { TimedEvent(event: $0, posted: now) }
    return state.withLock { state in
      guard !state.next.isPaused else {
        state.next.events += timed.filter(\.mustPlay)
        return false
      }
      state.next.listener = listener
      state.next.events += timed
      Self.trim(&state.next.events, at: now)
      return Self.schedule(&state)
    }
  }

  func take() -> Delivery {
    state.withLock { state in
      let delivery = state.next
      state.next = Delivery(isPaused: delivery.isPaused)
      state.isScheduled = false
      return delivery
    }
  }

  /// Bounds what a stalled renderer collects.
  private static func trim(_ events: inout [TimedEvent], at now: ContinuousClock.Instant) {
    events.removeAll { !$0.isWanted(at: now) }
    var excess = events.count { !$0.mustPlay } - eventLimit
    events.removeAll { event in
      guard excess > 0, !event.mustPlay else { return false }
      excess -= 1
      return true
    }
  }

  private static func schedule(_ state: inout State) -> Bool {
    defer { state.isScheduled = true }
    return !state.isScheduled
  }
}
