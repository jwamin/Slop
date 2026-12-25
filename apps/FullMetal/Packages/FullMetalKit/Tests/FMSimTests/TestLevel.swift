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
    enemies: [SIMD3<Float>] = [SIMD3(0, 0, -15)]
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
      playerSpawn: SpawnPoint(position: player, yaw: yaw),
      enemySpawns: enemies.map { SpawnPoint(position: $0) })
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
