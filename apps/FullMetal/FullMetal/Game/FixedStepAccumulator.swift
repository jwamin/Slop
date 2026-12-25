/// Turns uneven frame durations into whole simulation ticks.
nonisolated struct FixedStepAccumulator {
  let step: Double
  /// The most ticks one frame may run; time beyond that is dropped.
  let maximumSteps: Int
  private(set) var remainder = 0.0

  /// Adds a frame's duration and returns how many ticks are now due.
  mutating func advance(by duration: Double) -> Int {
    remainder += max(duration, 0)
    // The tolerance keeps rounding from turning a whole tick into none.
    let due = Int((remainder + 1e-9) / step)
    if due > maximumSteps {
      remainder = remainder.truncatingRemainder(dividingBy: step)
      return maximumSteps
    }
    remainder = max(remainder - Double(due) * step, 0)
    return due
  }

  /// How far into the next tick the frame is, 0...1.
  var alpha: Float { Float(min(remainder / step, 1)) }

  mutating func reset() {
    remainder = 0
  }
}
