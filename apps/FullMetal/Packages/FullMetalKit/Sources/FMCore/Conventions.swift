/// Conventions every module follows. This type holds only the shared constants.
///
/// - Units: metres, seconds, radians. Scalars are `Float`; accumulated time is `Double`.
/// - Axes: right-handed, +x east, +y up, +z south. "Forward" at yaw 0 is -z.
/// - Yaw: rotation about +y. Positive turns left (counter-clockwise seen from above).
///   `yaw = atan2(-direction.x, -direction.z)`.
/// - Pitch: rotation about the camera's +x. Positive looks up. Clamped to `maximumPitch`.
/// - Positions of actors and models are at the feet (bottom centre); the eye is
///   `ActorMetrics.playerEyeHeight` above. Models face -z at yaw 0.
/// - Winding: front faces are counter-clockwise seen from outside. Metal defaults to
///   clockwise, so the renderer must set the front-facing winding to counter-clockwise.
/// - View space: right-handed, camera looks down -z. Clip z is 0...1, reverse-Z:
///   the near plane maps to 1, infinity to 0. Clear depth to 0 and compare with "greater".
/// - Matrices: column-major, `clip = projection * view * model * position`.
/// - Texture coordinates: origin top-left.
/// - Colours: linear.
public enum Conventions {
  /// Largest absolute camera pitch.
  public static let maximumPitch: Float = 89 * .pi / 180

  /// Length of one simulation tick in seconds.
  public static let tickDuration: Double = 1.0 / 60.0

  /// Value of a "seconds since" field when the thing has never happened.
  public static let neverAge: Float = 1_000
}

/// Sizes that the simulation's collision and the generated models must agree on.
public enum ActorMetrics {
  /// Height of the camera above the player's feet.
  public static let playerEyeHeight: Float = 1.65
  /// Collision radius of the player.
  public static let playerRadius: Float = 0.35
  /// Collision radius of an enemy.
  public static let enemyRadius: Float = 0.5
  /// Height of an enemy from feet to top.
  public static let enemyHeight: Float = 1.8
}
