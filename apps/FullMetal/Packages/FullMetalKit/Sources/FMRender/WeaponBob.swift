import simd

/// The weapon's sway while the player walks: a small figure of eight in view space.
///
/// Presentation only, so aim is unaffected. The phase follows the distance walked and the size
/// eases towards the current speed, which makes it the same at every frame rate.
struct WeaponBob {
  /// Metres walked in one figure of eight, which is two steps.
  private static let stride: Float = 3.2
  private static let walkSpeed: Float = 4.5
  private static let sprintSpeed: Float = 7
  /// How much larger than walking the sway is at full sprint.
  private static let sprintGain: Float = 0.8
  /// Seconds in which the size closes about two thirds of the gap to its target.
  private static let response: Float = 0.1
  /// Sideways and upward reach at walking speed, in metres.
  private static let reach = SIMD2<Float>(0.011, 0.007)

  private var phase: Float = 0
  /// 0 at rest, 1 walking, above 1 sprinting.
  private var amount: Float = 0

  /// Moves on by one frame.
  ///
  /// - Parameters:
  ///   - distance: Metres the player moved over the ground since the previous frame.
  ///   - deltaTime: Seconds since the previous frame; 0 leaves the bob as it is.
  ///   - isAirborne: True while falling, when there are no steps.
  mutating func advance(distance: Float, deltaTime: Float, isAirborne: Bool) {
    guard deltaTime > 0 else { return }
    let speed = distance / deltaTime
    var target: Float = 0
    if !isAirborne, speed > 0.2 {
      let sprint = simd_clamp(
        (speed - Self.walkSpeed) / (Self.sprintSpeed - Self.walkSpeed), 0, 1)
      target = min(speed / Self.walkSpeed, 1) + sprint * Self.sprintGain
      phase = (phase + distance / Self.stride * 2 * .pi)
        .truncatingRemainder(dividingBy: 2 * .pi)
    }
    amount += (target - amount) * (1 - exp(-deltaTime / Self.response))
    if target == 0, amount < 0.005 {
      amount = 0
      phase = 0
    }
  }

  /// Where the weapon sits now relative to rest, in view space.
  var offset: SIMD3<Float> {
    SIMD3(Self.reach.x * amount * sin(phase), Self.reach.y * amount * sin(2 * phase), 0)
  }
}
