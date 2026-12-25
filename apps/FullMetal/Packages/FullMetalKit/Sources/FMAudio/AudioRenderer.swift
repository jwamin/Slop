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
    // Events posted before a pause play before it; those after a resume play after it.
    if !delivery.isPaused {
      playback.setPaused(false)
    }
    if let listener = delivery.listener {
      playback.update(listener: listener, events: delivery.events)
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
    /// The latest listener, or `nil` if there was no update.
    var listener: CameraPose?
    var events: [GameEvent] = []
  }

  private struct State {
    var next = Delivery()
    var isReady = false
    var isScheduled = false
  }

  /// The most events kept for one delivery; the oldest are dropped first.
  static let eventLimit = 64

  private let state = Mutex(State())

  /// Returns true if the caller must schedule a delivery.
  func post(paused: Bool) -> Bool {
    state.withLock { state in
      state.next.isPaused = paused
      return Self.schedule(&state)
    }
  }

  /// Returns true if the caller must schedule a delivery. Events are dropped while the output
  /// is not ready.
  func post(listener: CameraPose, events: [GameEvent]) -> Bool {
    state.withLock { state in
      guard !state.next.isPaused else { return false }
      state.next.listener = listener
      if state.isReady {
        state.next.events += events
        state.next.events.removeFirst(max(state.next.events.count - Self.eventLimit, 0))
      }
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

  func setReady(_ ready: Bool) {
    state.withLock { state in
      state.isReady = ready
      if !ready {
        state.next.events = []
      }
    }
  }

  private static func schedule(_ state: inout State) -> Bool {
    defer { state.isScheduled = true }
    return !state.isScheduled
  }
}
