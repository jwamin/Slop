import FMCore
import FMSim
import simd

/// A small flat level built for the tests.
enum TestLevel {
  /// A square of side 40 m centred on the origin, 1 m above water unless `height` says else.
  static func make(
    height: (Float, Float) -> Float = { _, _ in 1 },
    colliders: [Collider] = [],
    player: SIMD3<Float> = SIMD3(0, 0, 0),
    yaw: Float = 0,
    enemies: [SIMD3<Float>] = [SIMD3(0, 0, -15)],
    slabs: [Slab] = []
  ) -> LevelData {
    let side = 41
    var heights: [Float] = []
    for row in 0..<side {
      for column in 0..<side {
        heights.append(height(Float(column) - 20, Float(row) - 20))
      }
    }
    return LevelData(
      terrain: Heightfield(
        origin: SIMD2(-20, -20), cellSize: 1, columns: side, rows: side, heights: heights),
      waterLevel: 0,
      colliders: colliders,
      slabs: slabs,
      playerSpawn: SpawnPoint(position: player, yaw: yaw),
      enemySpawns: enemies.map { SpawnPoint(position: $0) })
  }

  /// A flat floor covering `x` and `z`.
  static func deck(
    x: ClosedRange<Float>, z: ClosedRange<Float>, top: Float, thickness: Float = 0.3
  ) -> Slab {
    Slab(
      corners: [
        SIMD2(x.lowerBound, z.lowerBound), SIMD2(x.upperBound, z.lowerBound),
        SIMD2(x.upperBound, z.upperBound), SIMD2(x.lowerBound, z.upperBound),
      ], top: top, thickness: thickness, surface: .stone)
  }

  /// A smooth flight from the middle of its foot to the middle of its head.
  static func flight(
    from foot: SIMD3<Float>, to head: SIMD3<Float>, width: Float = 1.2, thickness: Float = 0.3
  ) -> Slab {
    let along = simd_normalize(SIMD2(head.x - foot.x, head.z - foot.z))
    let side = SIMD3(-along.y, 0, along.x) * (width / 2)
    return Slab(
      top: [foot + side, foot - side, head - side, head + side], thickness: thickness,
      surface: .metal)
  }

  /// Three floors, 3.8 m apart, to the north of the origin, with a flight from the ground to
  /// the first and, through an opening in the second, from the first to the second.
  static var building: [Slab] {
    [
      flight(from: SIMD3(0, 1, -1.4), to: SIMD3(0, 4.8, -8)),
      deck(x: -10...10, z: -18 ... -8, top: 4.8),
      flight(from: SIMD3(4.6, 4.8, -9), to: SIMD3(4.6, 8.6, -15.6)),
      deck(x: -10...4, z: -18 ... -8, top: 8.6),
      deck(x: 5.2...10, z: -18 ... -8, top: 8.6),
      deck(x: 4...5.2, z: -9 ... -8, top: 8.6),
      deck(x: 4...5.2, z: -18 ... -15.6, top: 8.6),
    ]
  }

  static func wall(
    x: Float, z: Float, halfWidth: Float, halfDepth: Float = 0.05, yaw: Float = 0
  ) -> Collider {
    Collider(
      shape: .box(
        center: SIMD3(x, 2.5, z), halfExtents: SIMD3(halfWidth, 1.5, halfDepth), yaw: yaw),
      surface: .metal)
  }

  /// One motionless, harmless enemy that appears at once.
  static var targetPractice: SimulationTunables {
    var tunables = SimulationTunables()
    tunables.openingDelay = 0
    tunables.spawnDuration = 0
    tunables.attackDamage = 0
    tunables.minimumSpawnDistance = 0
    tunables.waves = [.init(enemyCount: 1, enemySpeed: 0, spawnInterval: 0)]
    return tunables
  }
}

extension Simulation {
  /// Walks to `(x, z)`, returning every state on the way, and stops there or after
  /// `limit` ticks.
  @discardableResult
  mutating func walk(to x: Float, _ z: Float, limit: Int = 600) -> [PlayerState] {
    var states: [PlayerState] = []
    for _ in 0..<limit {
      let player = snapshot.player
      let offset = SIMD3(x - player.position.x, 0, z - player.position.z)
      let distance = simd_length(offset)
      guard distance > 0.15 else { break }
      let turn = wrapAngle(Look.yaw(facing: offset) - player.yaw)
      _ = step(InputFrame(move: SIMD2(0, min(distance, 1)), look: SIMD2(turn, 0)))
      states.append(snapshot.player)
    }
    return states
  }

  @discardableResult
  mutating func run(_ ticks: Int, _ input: InputFrame = InputFrame()) -> [GameEvent] {
    (0..<ticks).flatMap { _ in step(input) }
  }

  /// Turns and pitches so that the camera looks at `target`.
  mutating func aim(at target: SIMD3<Float>) {
    let offset = target - snapshot.player.eyePosition
    let yaw = Look.yaw(facing: offset)
    let pitch = atan2(offset.y, simd_length(SIMD2(offset.x, offset.z)))
    _ = step(
      InputFrame(
        look: SIMD2(wrapAngle(yaw - snapshot.player.yaw), pitch - snapshot.player.pitch)))
  }
}
