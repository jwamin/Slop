import FMCore
import Testing
import simd

@testable import FMAssets

private let level = WorldGenerator.makeWorld().level

/// The collision rules of `Conventions`, applied to an actor standing at `(x, z)`.
private func canStand(x: Float, z: Float, radius: Float, height: Float) -> Bool {
  let terrain = level.terrain
  let ground = terrain.height(x: x, z: z)
  if level.waterLevel - ground > level.maximumWadeDepth { return false }
  if x < terrain.origin.x + radius || x > terrain.maximum.x - radius { return false }
  if z < terrain.origin.y + radius || z > terrain.maximum.y - radius { return false }
  let low = ground + 0.05
  let high = ground + height
  for collider in level.colliders {
    switch collider.shape {
    case .box(let center, let half, let yaw):
      if center.y - half.y >= high || center.y + half.y <= low { continue }
      // Cheap rejection before the trigonometry.
      let reach = half.x + half.z + radius
      if abs(x - center.x) > reach || abs(z - center.z) > reach { continue }
      let d = SIMD3(x, 0, z) - SIMD3(center.x, 0, center.z)
      let localX = d.x * cos(yaw) - d.z * sin(yaw)
      let localZ = d.x * sin(yaw) + d.z * cos(yaw)
      let outside = SIMD2(max(abs(localX) - half.x, 0), max(abs(localZ) - half.z, 0))
      if simd_length(outside) < radius { return false }
    case .cylinder(let base, let size, let tall):
      if base.y >= high || base.y + tall <= low { continue }
      if simd_distance(SIMD2(x, z), SIMD2(base.x, base.z)) < radius + size { return false }
    }
  }
  return true
}

/// Flood fill over a fine grid from the player spawn.
private struct Reach {
  static let cell: Float = 0.3
  let radius: Float
  private var visited: Set<SIMD2<Int32>> = []

  init(radius: Float, height: Float) {
    self.radius = radius
    let start = Reach.key(level.playerSpawn.position)
    var frontier = [start]
    visited = [start]
    let maximumRise = tan(ActorMetrics.maximumWalkableSlope) * Reach.cell
    while let current = frontier.popLast() {
      let from = SIMD2(Float(current.x), Float(current.y)) * Reach.cell
      for step: SIMD2<Int32> in [SIMD2(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)] {
        let next = current &+ step
        if visited.contains(next) { continue }
        let p = SIMD2(Float(next.x), Float(next.y)) * Reach.cell
        let rise =
          level.terrain.height(x: p.x, z: p.y) - level.terrain.height(x: from.x, z: from.y)
        guard rise <= maximumRise, canStand(x: p.x, z: p.y, radius: radius, height: height)
        else { continue }
        visited.insert(next)
        frontier.append(next)
      }
    }
  }

  static func key(_ p: SIMD3<Float>) -> SIMD2<Int32> {
    SIMD2(Int32((p.x / cell).rounded()), Int32((p.z / cell).rounded()))
  }

  func contains(_ p: SIMD3<Float>) -> Bool { visited.contains(Reach.key(p)) }
}

struct LevelTests {
  @Test func spawnsAreOnTheGroundAndClear() {
    #expect(level.enemySpawns.count >= 5)
    for (spawn, radius) in [(level.playerSpawn, ActorMetrics.playerRadius)]
      + level.enemySpawns.map({ ($0, ActorMetrics.enemyRadius) })
    {
      let p = spawn.position
      #expect(p.y == level.terrain.height(x: p.x, z: p.z))
      #expect(p.y > level.waterLevel)
      #expect(canStand(x: p.x, z: p.z, radius: radius + 0.1, height: ActorMetrics.playerHeight))
    }
  }

  @Test func enemySpawnsAreAwayFromThePlayer() {
    for spawn in level.enemySpawns {
      #expect(simd_distance(spawn.position, level.playerSpawn.position) > 20)
    }
  }

  @Test(arguments: [
    (ActorMetrics.playerRadius, ActorMetrics.playerHeight),
    (ActorMetrics.enemyRadius, ActorMetrics.enemyHeight),
  ])
  func everyEnemySpawnIsReachableFromThePlayer(radius: Float, height: Float) {
    let reach = Reach(radius: radius, height: height)
    for spawn in level.enemySpawns {
      #expect(reach.contains(spawn.position), "unreachable: \(spawn.position)")
    }
    // Sand, the atrium, both wings and the courtyard.
    for p in [
      SIMD3<Float>(0, 0, -49), Layout.ring(0, 66, 0), Layout.ring(-0.4, 66, 0),
      Layout.ring(0.4, 76, 0), Layout.ring(0, 30, 0),
    ] {
      #expect(reach.contains(p), "unreachable: \(p)")
    }
    #expect(!reach.contains(SIMD3(0, 0, -70)))
  }

  @Test func bordersLieBelowWadingDepth() {
    let terrain = level.terrain
    for row in 0..<terrain.rows {
      for column in 0..<terrain.columns
      where row == 0 || column == 0 || row == terrain.rows - 1 || column == terrain.columns - 1 {
        let depth = level.waterLevel - terrain.position(column: column, row: row).y
        #expect(depth > level.maximumWadeDepth)
      }
    }
  }

  @Test func theSeaIsNorthOfThePlayer() {
    #expect(level.terrain.height(x: 0, z: -75) < level.waterLevel - 1)
    #expect(!level.surfPoints.isEmpty)
    for point in level.surfPoints {
      #expect(abs(level.terrain.height(x: point.x, z: point.z) - level.waterLevel) < 0.15)
    }
  }

  /// Floors are drawn just above the terrain, so it must be flat under them.
  @Test func theBuildingAndForecourtStandOnFlatGround() {
    for angle in stride(from: -Layout.halfAngle, through: Layout.halfAngle, by: 0.05) {
      for radius in stride(from: Layout.innerRadius, through: Layout.outerRadius + 4, by: 1) {
        let p = Layout.ring(angle, radius, 0)
        #expect(level.terrain.height(x: p.x, z: p.z) == Layout.floorY)
      }
    }
  }
}
