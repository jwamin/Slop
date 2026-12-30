import simd

/// Dead zones, response curves and sensitivities.
public struct InputTuning: Sendable, Equatable {
  /// Stick deflection below this is ignored.
  public var innerDeadZone: Float = 0.15
  /// Stick deflection above this counts as full.
  public var outerDeadZone: Float = 0.95
  /// Exponent applied to the look stick's deflection; above 1 gives finer aim near the centre.
  public var lookExponent: Float = 2
  /// Yaw and pitch at full deflection, in radians per second.
  public var stickLookRate = SIMD2<Float>(3.2, 2.2)
  /// Radians per mouse count.
  public var mouseSensitivity: Float = 0.0025
  /// Whether pushing up looks down.
  public var invertsVerticalLook = false

  /// Creates the default tuning.
  public init() {}

  /// Applies the radial dead zone and a response curve, keeping the direction.
  ///
  /// - Returns: A vector of length 0...1.
  public func shaped(_ stick: SIMD2<Float>, exponent: Float = 1) -> SIMD2<Float> {
    let length = simd_length(stick)
    guard length > innerDeadZone else { return .zero }
    let range = max(outerDeadZone - innerDeadZone, .ulpOfOne)
    let scaled = min((length - innerDeadZone) / range, 1)
    return stick / length * pow(scaled, exponent)
  }
}
