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
/// - Colours: linear, and authored as process inks (`InkColor`). The renderer's last pass
///   holds the picture to the range of those inks (`InkTable`).
///
/// Surfaces and levels:
/// - The level is solid terrain (`Heightfield`), `Slab`s and `Collider`s. There may be any
///   number of floors above one another. The ground floor, indoors too, is terrain: floor
///   meshes drawn over it sit 1-2 cm above it, to avoid z-fighting, and have no slab.
/// - Every other surface an actor can stand on is a slab: upper floors, decks, roofs,
///   bridges, landings and stairs. Meshes drawn over a slab follow its top the same way.
/// - Actors never stand on colliders.
/// - Ground at `(x, z)` for an actor with its feet at `feet` is the highest of the terrain
///   and the walkable slabs there whose top is at most `ActorMetrics.stepHeight` above
///   `feet` (`LevelData.groundHeight(x:z:feet:)`). The terrain counts however high it is.
///   Support is judged at the actor's centre only, so its body may overhang an edge.
/// - A slab is walkable if its top is no steeper than
///   `ActorMetrics.maximumWalkableSlope` and it is at least `Slab.narrowestFloor` wide in
///   plan. A narrower slab, a sloped rail say, blocks and stops shots and sight like any
///   other, but nothing stands, lands or paths on it. Floors, filler strips included, are
///   therefore built at least that wide.
///
/// Actors and obstacles:
/// - Actors are vertical cylinders (`ActorMetrics` radius and height).
/// - A collider blocks movement if it overlaps the actor's height, from 0.05 m above the
///   feet to the top of the actor. Colliders are never stepped onto.
/// - A slab blocks movement as `Slab.obstructs` says: its sides are walls where its top is
///   more than a step above the feet and its underside is below the head. So a deck overhead
///   does not block, a low one and the underside of stairs do, and an edge within a step is
///   walked onto.
/// - A move is judged at its destination. With `ground` the ground there for the current
///   feet, colliders and slabs are tested with the feet at `ground`, or at the current
///   height when the move leaves the actor in the air.
/// - An actor that overlaps a collider or an obstructing slab (after a fall, say) is pushed
///   out horizontally by the shortest way, and a move that lessens an overlap is never
///   refused for that overlap, so nothing can trap it.
/// - All colliders and all slabs stop shots and sight, from every side.
/// - On terrain, actors cannot move uphill onto ground steeper than
///   `ActorMetrics.maximumWalkableSlope`, nor further into water where
///   `waterLevel - ground` exceeds `LevelData.maximumWadeDepth`. A slab that is not walkable
///   is not ground; builders keep steep ones where nothing can fall onto them, as an actor
///   would fall through their top until pushed clear.
/// - Actors stay inside the heightfield, at least their radius from its edges. Every border
///   sample lies deeper than `maximumWadeDepth` under water.
///
/// Steps and falling:
/// - A grounded actor whose new ground is within `stepHeight` below its feet goes straight
///   to it, so it walks down slopes and small steps without falling.
/// - The player, finding the ground further below, is airborne: it keeps horizontal control,
///   and each tick `velocity.y` decreases by `gravity` times the tick, then the feet move by
///   `velocity.y` times the tick. It lands, with `velocity.y` 0, when the feet reach the
///   ground, found with the feet of the tick's start. Falling does no damage. The slope and
///   water rules do not apply in the air.
/// - `PlayerState.isAirborne` is true exactly while airborne; on the ground `velocity.y` is
///   0, also on a slope.
/// - Enemies never step off edges: a move whose ground is more than `stepHeight` below
///   their feet is refused, whether it comes from walking or from being pushed. They reach
///   other floors by stairs.
/// - An enemy attacks only across a small height difference (the simulation's choice) and
///   with clear sight, not through a floor.
///
/// Building for these rules:
/// - `SpawnPoint.position.y` is the floor the actor appears on; it is placed on the ground
///   found with that height as its feet. There are spawn points on every floor.
/// - A doorway is a gap between obstacles at least 1.2 m wide with nothing lower than
///   2.2 m above the floor. Stairs, landings and bridges keep the same clear width between
///   their rails and the same headroom, so decks have openings above stairs.
/// - Stairs are one or more sloped slabs, no steeper than 30 degrees so that neighbouring
///   pieces stay within a step under an actor's radius, meeting floors and each other with
///   no difference in height. Drawn treads follow the slope and have no collision.
/// - Rails and balustrades are colliders (or thin slabs where they slope). A gap in one is
///   how the player drops off a balcony or roof.
/// - No collider stands where the player can fall onto it: colliders are not ground, so a
///   top that can be landed on is a slab.
///
/// Destroyed enemies:
/// - A destroyed enemy stays in the snapshot as `.dying`, then leaves it. Its power cell
///   explodes as it leaves (within the same `epoch`); presentation shows the overload
///   before and the blast from that moment, where the enemy last was.
///   `GameEvent.enemyExploded` marks the same tick.
/// - The app keeps stepping after the match ends until no enemy is `.dying`, so that the
///   last one explodes too.
public enum Conventions {
  /// Largest absolute camera pitch.
  public static let maximumPitch: Float = 89 * .pi / 180

  /// Length of one simulation tick in seconds.
  public static let tickDuration: Double = 1.0 / 60.0

  /// Value of a "seconds since" field when the thing has never happened.
  public static let neverAge: Float = 1_000

  /// Downward acceleration of anything falling, in metres per second squared.
  public static let gravity: Float = 9.81

  /// Seconds a destroyed enemy stays in the snapshot before its power cell explodes. The
  /// simulation keeps it this long, so that presentation can time the overload by
  /// `EnemyState.activityTime`.
  public static let enemyDyingDuration: Float = 1
}

/// Sizes that the simulation's collision and the generated models must agree on.
public enum ActorMetrics {
  /// Height of the camera above the player's feet.
  public static let playerEyeHeight: Float = 1.65
  /// Collision radius of the player.
  public static let playerRadius: Float = 0.35
  /// Height of the player's collision cylinder.
  public static let playerHeight: Float = 1.8
  /// Steepest ground an actor can climb, as an angle from horizontal.
  public static let maximumWalkableSlope: Float = 40 * .pi / 180
  /// Highest step an actor walks up or down without stopping or falling.
  public static let stepHeight: Float = 0.35
  /// Collision radius of an enemy.
  public static let enemyRadius: Float = 0.5
  /// Height of an enemy from feet to top.
  public static let enemyHeight: Float = 1.8
}
