import FMCore
import Testing
import simd

@testable import FMAssets

private let level = WorldGenerator.makeWorld().level
private let sharedLevel = level

/// The level's colliders bucketed by the ground they cover, so that sampling a whole island
/// stays quick.
private struct Buckets {
  static let size: Float = 4
  private var cells: [SIMD2<Int32>: [Collider]] = [:]

  init(_ colliders: [Collider]) {
    for collider in colliders {
      let (center, reach): (SIMD2<Float>, Float) =
        switch collider.shape {
        case .box(let c, let half, _): (SIMD2(c.x, c.z), half.x + half.z)
        case .cylinder(let base, let radius, _): (SIMD2(base.x, base.z), radius)
        }
      // A margin wider than any actor.
      let low = Buckets.key(center - reach - 1)
      let high = Buckets.key(center + reach + 1)
      for x in low.x...high.x {
        for z in low.y...high.y { cells[SIMD2(x, z), default: []].append(collider) }
      }
    }
  }

  private static func key(_ p: SIMD2<Float>) -> SIMD2<Int32> {
    SIMD2(Int32((p.x / size).rounded(.down)), Int32((p.y / size).rounded(.down)))
  }

  func near(x: Float, z: Float) -> [Collider] { cells[Buckets.key(SIMD2(x, z))] ?? [] }
}

private let buckets = Buckets(level.colliders)

/// The collision rules of `Conventions`, applied to an actor standing at `(x, z)`.
private func canStand(
  x: Float, z: Float, radius: Float, height: Float, in level: LevelData = level
) -> Bool {
  let terrain = level.terrain
  let ground = terrain.height(x: x, z: z)
  if level.waterLevel - ground > level.maximumWadeDepth { return false }
  if x < terrain.origin.x + radius || x > terrain.maximum.x - radius { return false }
  if z < terrain.origin.y + radius || z > terrain.maximum.y - radius { return false }
  let low = ground + 0.05
  let high = ground + height
  // Only the default level is bucketed.
  let colliders = level == sharedLevel ? buckets.near(x: x, z: z) : level.colliders
  for collider in colliders {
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
  @Test(arguments: [WorldGenerator.defaultSeed, 1, 99])
  func spawnsAreOnTheGroundAndClear(seed: UInt64) {
    let level = WorldGenerator.makeWorld(seed: seed).level
    #expect(level.enemySpawns.count >= 5)
    for (spawn, radius) in [(level.playerSpawn, ActorMetrics.playerRadius)]
      + level.enemySpawns.map({ ($0, ActorMetrics.enemyRadius) })
    {
      let p = spawn.position
      #expect(p.y == level.terrain.height(x: p.x, z: p.z))
      #expect(p.y > level.waterLevel)
      #expect(
        canStand(
          x: p.x, z: p.z, radius: radius + 0.1, height: ActorMetrics.playerHeight, in: level))
    }
  }

  /// The camera must not get inside a boulder, so its collider encloses the drawn stone.
  @Test(arguments: [WorldGenerator.defaultSeed, 1, 7, 99])
  func largeRockCollidersEncloseTheirMeshes(seed: UInt64) throws {
    let world = WorldGenerator.makeWorld(seed: seed)
    let rocks = world.scene.staticInstances.filter {
      $0.material == Material.rock.rawValue && simd_length($0.transform.columns.0) > 1.4
    }
    #expect(rocks.count >= 6)
    for rock in rocks {
      let origin = rock.transform.columns.3
      let collider = try #require(
        world.level.colliders.lazy.compactMap { collider -> (SIMD3<Float>, Float, Float)? in
          guard case .cylinder(let base, let radius, let height) = collider.shape,
            base.x == origin.x, base.z == origin.z
          else { return nil }
          return (base, radius, height)
        }.first)
      for vertex in world.scene.meshes[rock.mesh].vertices {
        let p = rock.transform * SIMD4(vertex.position, 1)
        #expect(simd_distance(SIMD2(p.x, p.z), SIMD2(origin.x, origin.z)) <= collider.1 + 1e-3)
        #expect(p.y <= collider.0.y + collider.2 + 1e-3)
      }
    }
  }

  @Test func palmTrunksStopShotsAllTheWayUp() {
    let world = WorldGenerator.makeWorld()
    let palms = world.scene.staticInstances.filter { $0.material == Material.bark.rawValue }
      .filter { world.scene.meshes[$0.mesh].vertices.contains { $0.position.y > 6 } }
    #expect(!palms.isEmpty)
    for palm in palms {
      for vertex in world.scene.meshes[palm.mesh].vertices {
        let p = palm.transform * SIMD4(vertex.position, 1)
        // Within a few centimetres of some cylinder of the trunk.
        let covered = world.level.colliders.contains {
          guard case .cylinder(let base, let radius, let height) = $0.shape else { return false }
          return p.y >= base.y - 0.06 && p.y <= base.y + height + 0.06
            && simd_distance(SIMD2(p.x, p.z), SIMD2(base.x, base.z)) <= radius + 0.14
        }
        #expect(covered)
      }
    }
  }

  /// Both fronts of the ring have their doors open at every quarter.
  @Test(arguments: [0, 1, 2, 3])
  func doorsAreNotBlocked(quarter: Int) {
    let sides = [
      (RingBuilding.seaDoors, Layout.outerRadius, Float(-1), Float(4)),
      (RingBuilding.gardenDoors, Layout.innerRadius, -4, 1),
    ]
    for (doors, front, before, after) in sides {
      for (offset, width) in doors {
        let angle =
          Layout.quarters[quarter] + Float(offset) * Layout.bayAngle
        let along = SIMD3(cos(angle), 0, sin(angle))
        for radius in stride(from: front + before, through: front + after, by: 0.25) {
          for side in stride(from: -width / 2 + 0.4, through: width / 2 - 0.4, by: 0.25) {
            let p = Layout.ring(angle, radius, 0) + along * side
            #expect(
              canStand(
                x: p.x, z: p.z, radius: ActorMetrics.playerRadius,
                height: ActorMetrics.playerHeight), "door \(offset) blocked at \(p)")
          }
        }
      }
    }
  }

  /// Something solid stands on every line from the sea to the garden above the ground floor,
  /// so the ring has no gap anywhere, the closing one included.
  @Test func theRingIsClosedAllTheWayRound() {
    let y = Layout.floorY + Layout.groundStorey + 1.5
    var gaps: [Float] = []
    for step in 0..<2880 {
      let angle = Float(step) / 2880 * 2 * .pi
      let isSolid = stride(from: Layout.innerRadius - 1, through: Layout.outerRadius + 1, by: 0.04)
        .contains { radius in
          let p = Layout.ring(angle, radius, y)
          return buckets.near(x: p.x, z: p.z).contains { collider in
            switch collider.shape {
            case .box(let center, let half, let yaw):
              let d = p - center
              return abs(d.y) <= half.y && abs(d.x * cos(yaw) - d.z * sin(yaw)) <= half.x
                && abs(d.x * sin(yaw) + d.z * cos(yaw)) <= half.z
            case .cylinder(let base, let size, let tall):
              return p.y >= base.y && p.y <= base.y + tall
                && simd_distance(SIMD2(p.x, p.z), SIMD2(base.x, base.z)) <= size
            }
          }
        }
      if !isSolid { gaps.append(angle) }
    }
    #expect(gaps.isEmpty, "open at \(gaps.prefix(8))")
  }

  /// The drawn floor and decks have no missing piece.
  @Test func theFloorIsDrawnAllTheWayRound() {
    let world = WorldGenerator.makeWorld()
    for material in [Material.floor, .paving] {
      var covered = [Bool](repeating: false, count: 120)
      for instance in world.scene.staticInstances where instance.material == material.rawValue {
        let mesh = world.scene.meshes[instance.mesh]
        for start in stride(from: 0, to: mesh.indices.count, by: 3) {
          let middle =
            (0..<3).reduce(SIMD3<Float>.zero) {
              $0 + mesh.vertices[Int(mesh.indices[start + $1])].position
            } / 3
          let polar = Layout.polar(x: middle.x, z: middle.z)
          guard polar.radius > Layout.innerRadius - 1 else { continue }
          covered[(Int((polar.angle * 60 / .pi).rounded(.down)) + 120) % 120] = true
        }
      }
      #expect(covered.allSatisfy { $0 }, "\(material) has a gap")
    }
  }

  /// The boardwalks run into the paving with no bare ground between them.
  @Test(arguments: [0, 1, 2, 3])
  func theWalkToEveryEntranceIsSurfacedAllTheWay(quarter: Int) {
    let world = WorldGenerator.makeWorld()
    let surfaces = [Material.timber.rawValue, Material.paving.rawValue, Material.floor.rawValue]
    var triangles: [[SIMD2<Float>]] = []
    for instance in world.scene.staticInstances where surfaces.contains(instance.material) {
      let mesh = world.scene.meshes[instance.mesh]
      for start in stride(from: 0, to: mesh.indices.count, by: 3) {
        let v = (0..<3).map { mesh.vertices[Int(mesh.indices[start + $0])] }
        let onGround = v.allSatisfy {
          $0.normal.y > 0.9
            && abs($0.position.y - level.terrain.height(x: $0.position.x, z: $0.position.z)) < 0.03
        }
        if onGround { triangles.append(v.map { SIMD2($0.position.x, $0.position.z) }) }
      }
    }
    func covers(_ t: [SIMD2<Float>], _ p: SIMD2<Float>) -> Bool {
      let sides = (0..<3).map { i in
        let edge = t[(i + 1) % 3] - t[i]
        let to = p - t[i]
        return edge.x * to.y - edge.y * to.x
      }
      return sides.allSatisfy { $0 >= -1e-4 } || sides.allSatisfy { $0 <= 1e-4 }
    }
    let angle = Layout.quarters[quarter]
    let along = SIMD3(cos(angle), 0, sin(angle))
    for side: Float in [-2.9, 0.1, 2.9] {
      for radius in stride(from: Float(78), through: 104.9, by: 0.1) {
        let p = Layout.ring(angle, radius, 0) + along * side
        #expect(triangles.contains { covers($0, SIMD2(p.x, p.z)) }, "bare at \(p)")
      }
    }
  }

  @Test func enemySpawnsAreAwayFromThePlayer() {
    for spawn in level.enemySpawns {
      #expect(simd_distance(spawn.position, level.playerSpawn.position) > 20)
    }
  }

  /// Wherever the player is, a spawn point is near enough that nobody waits long, yet not on top
  /// of them.
  @Test func someSpawnIsNearEveryPartOfTheIsland() {
    for radius: Float in [0, 20, 40, 55, 71, 90] {
      for degrees in 0..<36 {
        let p = Layout.ring(Float(degrees) / 36 * 2 * .pi, radius, 0)
        let near = level.enemySpawns.filter {
          let distance = simd_distance(SIMD2($0.position.x, $0.position.z), SIMD2(p.x, p.z))
          return distance >= 12 && distance <= 45
        }
        #expect(near.count >= 2, "few spawns near \(p)")
      }
    }
  }

  @Test(arguments: [
    (ActorMetrics.playerRadius, ActorMetrics.playerHeight),
    (ActorMetrics.enemyRadius, ActorMetrics.enemyHeight),
  ])
  func everySpawnAndEveryPartOfTheIslandIsReachable(radius: Float, height: Float) {
    let reach = Reach(radius: radius, height: height)
    for spawn in level.enemySpawns {
      #expect(reach.contains(spawn.position), "unreachable: \(spawn.position)")
    }
    // Right round the garden, along the concourse and on the beach.
    var points: [SIMD3<Float>] = [SIMD3(0, 0, -49)]
    for degrees in stride(from: 0, to: 360, by: 5) {
      let angle = Float(degrees) / 180 * .pi
      points.append(Layout.ring(angle, 69.6, 0))
      points.append(Layout.ring(angle, 56, 0))
      points.append(Layout.ring(angle, 15.2, 0))
      points.append(Layout.ring(angle, 84, 0))
    }
    for turn in Layout.quarters {
      points.append(Layout.ring(turn, 103, 0))
    }
    for p in points {
      #expect(reach.contains(p), "unreachable: \(p)")
    }
    // The sea and the pond are closed.
    #expect(!reach.contains(SIMD3(0, 0, -70)))
    #expect(!reach.contains(Layout.ring(0, 7, 0)))
  }

  @Test func bordersLieBelowWadingDepth() {
    let terrain = level.terrain
    for row in 0..<terrain.rows {
      for column in 0..<terrain.columns
      where row == 0 || column == 0 || row == terrain.rows - 1 || column == terrain.columns - 1 {
        let depth = level.waterLevel - terrain.position(column: column, row: row).y
        #expect(depth > 1)
      }
    }
  }

  @Test(arguments: [WorldGenerator.defaultSeed, 1, 99])
  func theSeaAndItsSurfAreOnEverySide(seed: UInt64) {
    let level = WorldGenerator.makeWorld(seed: seed).level
    for degrees in stride(from: 0, to: 360, by: 5) {
      let angle = Float(degrees) / 180 * .pi
      let beach = Layout.ring(angle, 100, 0)
      let sea = Layout.ring(angle, 135, 0)
      #expect(level.terrain.height(x: beach.x, z: beach.z) > level.waterLevel)
      #expect(level.terrain.height(x: sea.x, z: sea.z) < level.waterLevel - 1)
    }
    var sectors = Set<Int>()
    for point in level.surfPoints {
      #expect(abs(level.terrain.height(x: point.x, z: point.z) - level.waterLevel) < 0.15)
      let angle = Layout.polar(x: point.x, z: point.z).angle + .pi
      sectors.insert(Int(angle / (2 * .pi) * 16) % 16)
    }
    #expect(sectors.count == 16)
  }

  /// Floors and walks are drawn just above the terrain, so it must be flat under them.
  @Test(arguments: [WorldGenerator.defaultSeed, 1, 99])
  func theRingAndGardenStandOnFlatGround(seed: UInt64) {
    let level = WorldGenerator.makeWorld(seed: seed).level
    for degrees in 0..<360 {
      let angle = Float(degrees) / 180 * .pi
      for radius in stride(from: Float(0), through: Layout.outerRadius + 4, by: 1) {
        let p = Layout.ring(angle, radius, 0)
        #expect(level.terrain.height(x: p.x, z: p.z) == Layout.floorY)
      }
    }
  }
}
