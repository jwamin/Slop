/// Decides which of a fixed number of voices plays a new sound.
struct VoicePool {
  private struct Voice {
    var priority = 0
    var startTime = 0.0
    var endTime = 0.0
  }

  private var voices: [Voice]

  init(count: Int) {
    voices = Array(repeating: Voice(), count: count)
  }

  /// The number of voices still sounding at `time`.
  func busyCount(at time: Double) -> Int {
    voices.count { $0.endTime > time }
  }

  /// Takes a free voice, or else the least important and oldest one that is no more important
  /// than the new sound. Returns `nil` if the sound should be dropped.
  mutating func claim(priority: Int, duration: Double, at time: Double) -> Int? {
    let free = voices.firstIndex { $0.endTime <= time }
    let stolen = voices.indices
      .filter { voices[$0].priority <= priority }
      .min {
        (voices[$0].priority, voices[$0].startTime) < (voices[$1].priority, voices[$1].startTime)
      }
    guard let index = free ?? stolen else { return nil }
    voices[index] = Voice(priority: priority, startTime: time, endTime: time + duration)
    return index
  }

  mutating func releaseAll() {
    voices = Array(repeating: Voice(), count: voices.count)
  }
}
