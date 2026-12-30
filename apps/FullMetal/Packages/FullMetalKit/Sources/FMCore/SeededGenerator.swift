/// A deterministic SplitMix64 random number generator.
///
/// Use the methods here rather than `Float.random(in:using:)`, whose algorithm the standard
/// library does not promise to keep.
public struct SeededGenerator: RandomNumberGenerator, Sendable, Equatable {
  private var state: UInt64

  /// Creates a generator whose sequence depends only on `seed`.
  public init(seed: UInt64) {
    state = seed
  }

  /// Returns the next 64 random bits.
  public mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }

  /// Returns a value in `0..<1`.
  public mutating func nextUnitFloat() -> Float {
    Float(next() >> 40) * 0x1p-24
  }

  /// Returns a value in the given range.
  public mutating func float(in range: ClosedRange<Float>) -> Float {
    range.lowerBound + (range.upperBound - range.lowerBound) * nextUnitFloat()
  }

  /// Returns a value in `0..<count`. `count` must be positive.
  public mutating func int(below count: Int) -> Int {
    precondition(count > 0, "count must be positive")
    return Int(next() % UInt64(count))
  }
}
