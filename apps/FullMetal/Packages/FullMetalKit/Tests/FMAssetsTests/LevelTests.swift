import FMCore
import Testing
import simd

@testable import FMAssets

private let world = WorldGenerator.makeWorld()
private let level = world.level

/// The level's colliders bucketed by the ground they cover, so that sampling a whole island
/// stays quick.
private struct Buckets {
  static let size: Float = 4
  private var colliderCells: [SIMD2<Int32>: [Collider]] = [:]
  private var slabCells: [SIMD2<Int32>: [Slab]] = [:]

  init(_ level: LevelData) {
    for collider in level.colliders {
      let (center, reach): (SIMD2<Float>, Float) =
        switch collider.shape {
        case .box(let c, let half, _): (SIMD2(c.x, c.z), half.x + half.z)
        case .cylinder(let base, let radius, _): (SIMD2(base.x, base.z), radius)
        }
      // A margin wider than any actor.
      for key in Buckets.keys(center - reach - 1, center + reach + 1) {
        colliderCells[key, default: []].append(collider)
      }
    }
    for slab in level.slabs {
      for key in Buckets.keys(slab.minimum - 1, slab.maximum + 1) {
        slabCells[key, default: []].append(slab)
      }
    }
  }

  private static func key(_ p: SIMD2<Float>) -> SIMD2<Int32> {
    SIMD2(Int32((p.x / size).rounded(.down)), Int32((p.y / size).rounded(.down)))
  }

  private static func keys(_ low: SIMD2<Float>, _ high: SIMD2<Float>) -> [SIMD2<Int32>] {
    let (a, b) = (key(low), key(high))
    return (a.x...b.x).flatMap { x in (a.y...b.y).map { SIMD2(x, $0) } }
  }

  func near(x: Float, z: Float) -> [Collider] { colliderCells[Buckets.key(SIMD2(x, z))] ?? [] }
  func slabs(x: Float, z: Float) -> [Slab] { slabCells[Buckets.key(SIMD2(x, z))] ?? [] }
}

private let buckets = Buckets(level)

/// `LevelData.groundHeight`, looking only at the slabs near the point.
private func ground(x: Float, z: Float, feet: Float) -> Float {
  buckets.slabs(x: x, z: z).reduce(level.terrain.height(x: x, z: z)) { ground, slab in
    max(ground, slab.support(x: x, z: z, feet: feet) ?? ground)
  }
}

/// The collision rules of `Conventions`, applied to an actor at `(x, z)` whose feet were at
/// `feet`; `nil` feet means on the terrain.
private func canStand(
  x: Float, z: Float, radius: Float, height: Float, feet: Float? = nil
) -> Bool {
  let terrain = level.terrain
  let floor = terrain.height(x: x, z: z)
  let stand = ground(x: x, z: z, feet: feet ?? floor)
  if stand == floor && level.waterLevel - floor > level.maximumWadeDepth { return false }
  if x < terrain.origin.x + radius || x > terrain.maximum.x - radius { return false }
  if z < terrain.origin.y + radius || z > terrain.maximum.y - radius { return false }
  return !isBlocked(x: x, z: z, radius: radius, height: height, at: stand)
}

/// Whether a slab or collider overlaps an actor with its feet at `stand`.
private func isBlocked(x: Float, z: Float, radius: Float, height: Float, at stand: Float) -> Bool {
  let low = stand + 0.05
  let high = stand + height
  if buckets.slabs(x: x, z: z).contains(where: {
    $0.obstructs(x: x, z: z, radius: radius, feet: stand, height: height)
  }) {
    return true
  }
  for collider in buckets.near(x: x, z: z) {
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
      if simd_length(outside) < radius { return true }
    case .cylinder(let base, let size, let tall):
      if base.y >= high || base.y + tall <= low { continue }
      if simd_distance(SIMD2(x, z), SIMD2(base.x, base.z)) < radius + size { return true }
    }
  }
  return false
}

/// Flood fill over a fine grid from the player spawn, over every floor. It never steps off an
/// edge, as enemies may not.
private struct Reach {
  static let cell: Float = 0.25
  private var visited: Set<SIMD3<Int32>> = []
  /// Where nothing stops a step off an edge, at the height stepped from.
  private(set) var falls: [SIMD3<Float>] = []

  init(radius: Float, height: Float) {
    let spawn = level.playerSpawn.position
    let start = Reach.key(spawn.x, spawn.y, spawn.z)
    var frontier = [(SIMD2(start.x, start.z), spawn.y)]
    visited = [start]
    let maximumRise = tan(ActorMetrics.maximumWalkableSlope) * Reach.cell
    while let (current, feet) = frontier.popLast() {
      let from = SIMD2(Float(current.x), Float(current.y)) * Reach.cell
      for step: SIMD2<Int32> in [SIMD2(1, 0), SIMD2(-1, 0), SIMD2(0, 1), SIMD2(0, -1)] {
        let next = current &+ step
        let p = SIMD2(Float(next.x), Float(next.y)) * Reach.cell
        let stand = ground(x: p.x, z: p.y, feet: feet)
        let key = Reach.key(p.x, stand, p.y)
        if stand < feet - ActorMetrics.stepHeight {
          // A move that leaves the actor in the air is judged at its current height.
          if !isBlocked(x: p.x, z: p.y, radius: radius, height: height, at: feet) {
            falls.append(SIMD3(p.x, feet, p.y))
          }
          continue
        }
        if visited.contains(key) { continue }
        if stand == level.terrain.height(x: p.x, z: p.y),
          stand - level.terrain.height(x: from.x, z: from.y) > maximumRise
        {
          continue
        }
        guard canStand(x: p.x, z: p.y, radius: radius, height: height, feet: feet) else {
          continue
        }
        visited.insert(key)
        frontier.append((next, stand))
      }
    }
  }

  /// Surfaces above one another are at least a doorway apart, so 1.9 m bands tell them apart.
  private static func key(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Int32> {
    SIMD3(
      Int32((x / cell).rounded()), Int32(((y - Layout.floorY) / 1.9).rounded()),
      Int32((z / cell).rounded()))
  }

  func contains(_ p: SIMD3<Float>) -> Bool { visited.contains(Reach.key(p.x, p.y, p.z)) }
}

struct LevelTests {
  @Test(arguments: [WorldGenerator.defaultSeed, 1, 99])
  func spawnsAreOnTheGroundAndClear(seed: UInt64) {
    let other = WorldGenerator.makeWorld(seed: seed).level
    #expect(other.enemySpawns.count >= 5)
    for (spawn, radius) in [(other.playerSpawn, ActorMetrics.playerRadius)]
      + other.enemySpawns.map({ ($0, ActorMetrics.enemyRadius) })
    {
      let p = spawn.position
      #expect(p.y == other.groundHeight(x: p.x, z: p.z, feet: p.y))
      #expect(p.y > other.waterLevel)
    }
    // The building, and so what is clear in it, is the same whatever the seed.
    for spawn in other.enemySpawns where spawn.position.y > Layout.floorY + 1 {
      let p = spawn.position
      #expect(level.enemySpawns.contains { $0.position == p })
    }
    for spawn in level.enemySpawns + [level.playerSpawn] {
      let p = spawn.position
      #expect(
        canStand(
          x: p.x, z: p.z, radius: ActorMetrics.enemyRadius + 0.1,
          height: ActorMetrics.enemyHeight, feet: p.y), "blocked at \(p)")
    }
  }

  @Test(arguments: [1, 2, 3])
  func thereAreSpawnsOnEveryFloor(floor: Int) {
    let y = Layout.levelHeight(floor)
    #expect(level.enemySpawns.filter { $0.position.y == y }.count >= 4)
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
  @Test(arguments: [1, 2])
  func theRingIsClosedAllTheWayRound(floor: Int) {
    let y = Layout.levelHeight(floor) + 1.3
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
          guard polar.radius > Layout.innerRadius - 1, middle.y < Layout.floorY + 0.5 else {
            continue
          }
          covered[(Int((polar.angle * 60 / .pi).rounded(.down)) + 120) % 120] = true
        }
      }
      #expect(covered.allSatisfy { $0 }, "\(material) has a gap")
    }
  }

  /// The boardwalks run into the paving with no bare ground between them.
  @Test(arguments: [0, 1, 2, 3])
  func theWalkToEveryEntranceIsSurfacedAllTheWay(quarter: Int) {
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
    var points: [SIMD3<Float>] = [SIMD3(0, Layout.floorY, -49)]
    points[0].y = level.terrain.height(x: 0, z: -49)
    for degrees in stride(from: 0, to: 360, by: 5) {
      let angle = Float(degrees) / 180 * .pi
      for r: Float in [69.6, 56, 15.2, 84] {
        var p = Layout.ring(angle, r, 0)
        p.y = level.terrain.height(x: p.x, z: p.z)
        points.append(p)
      }
    }
    for turn in Layout.quarters {
      var p = Layout.ring(turn, 103, 0)
      p.y = level.terrain.height(x: p.x, z: p.z)
      points.append(p)
    }
    // Every upper floor and the roof: along the middle and both balconies of every wing, and
    // across every bridge.
    for floor in 1...3 {
      let y = Layout.levelHeight(floor)
      for turn in Layout.quarters {
        for i in 0..<UpperFloors.segments {
          let angle = UpperFloors.wingStart(turn) + (Float(i) + 0.5) * UpperFloors.segmentAngle
          for r: Float in [62.5, 69.8, 80] {
            points.append(Layout.ring(angle, r, y))
          }
        }
        for offset: Float in [-0.1, 0, 0.1] {
          points.append(Layout.ring(turn + offset, 71, y))
        }
      }
    }
    for p in points {
      #expect(reach.contains(p), "unreachable: \(p)")
    }
    // The sea and the pond are closed.
    #expect(!reach.contains(SIMD3(0, level.terrain.height(x: 0, z: -70), -70)))
    #expect(!reach.contains(Layout.ring(0, 7, Layout.floorY)))
  }

  /// A nose past the edge of a drop would look like a ledge that nobody can stand on.
  @Test func noNoseIsDrawnBelowTheDrops() {
    let shell = world.scene.staticInstances.filter { $0.material == Material.shell.rawValue }
      .flatMap { world.scene.meshes[$0.mesh].vertices.map(\.position) }
    for floor in 1...3 {
      let y = Layout.levelHeight(floor)
      let edge = Layout.deckRadii(floor).lowerBound
      let nose = shell.filter { p in
        let polar = Layout.polar(x: p.x, z: p.z)
        return p.y > y - 0.4 && p.y < y && polar.radius > edge - 0.36 && polar.radius < edge - 0.05
          && UpperFloors.dropAngles.contains {
            abs(remainder(polar.angle - $0, 2 * .pi)) < UpperFloors.segmentAngle / 2 - 0.005
          }
      }
      #expect(nose.isEmpty, "a ledge on floor \(floor) at \(nose.prefix(3))")
    }
  }

  /// The rails hold everywhere: the only ways off an edge are the gaps left to drop through.
  @Test func edgesAreRailedExceptAtTheDrops() {
    let reach = Reach(radius: ActorMetrics.playerRadius, height: ActorMetrics.playerHeight)
    var used = Set<SIMD2<Int>>()
    var leaks: [SIMD3<Float>] = []
    for p in reach.falls {
      let polar = Layout.polar(x: p.x, z: p.z)
      let floor = (1...3).first { abs(Layout.levelHeight($0) - p.y) < 0.01 }
      let gap = UpperFloors.dropAngles.firstIndex {
        abs(remainder(polar.angle - $0, 2 * .pi)) <= UpperFloors.segmentAngle / 2
      }
      if let floor, let gap, polar.radius < Layout.deckRadii(floor).lowerBound + 0.01 {
        used.insert(SIMD2(floor, gap))
      } else {
        leaks.append(p)
      }
    }
    #expect(leaks.isEmpty, "\(leaks.count) unrailed, first \(leaks.prefix(6))")
    // And every gap can be stepped through.
    #expect(used.count == 3 * UpperFloors.dropAngles.count)
  }

  /// The glass of a vault stays over its own atrium, so the roof beside it has no unseen wall.
  @Test func vaultsDoNotReachOverTheRoof() {
    var strips = 0
    for collider in level.colliders {
      guard case .box(let center, let half, let yaw) = collider.shape, collider.surface == .glass,
        center.y > Layout.roofY, abs(half.z - 0.8) < 0.001
      else { continue }
      strips += 1
      for side: Float in [-1, 1] {
        for end: Float in [-1, 1] {
          let corner = center + simd_quatf.yaw(yaw).act(SIMD3(side * half.x, 0, end * half.z))
          let polar = Layout.polar(x: corner.x, z: corner.z)
          let beyond = abs(remainder(polar.angle, .pi / 2)) - Layout.atriumHalfAngle
          #expect(beyond * polar.radius < 0.06, "\(beyond * polar.radius) m over the roof")
        }
      }
    }
    #expect(strips == 4 * 3 * 10)
  }

  @Test func stairsAreGentleAndJoinTheirFloors() {
    for (number, flight) in Circulation.flights.enumerated() {
      #expect(flight.from == number)
      let rise = Layout.levelHeight(number + 1) - Layout.levelHeight(number)
      #expect(atan(rise / abs(flight.top - flight.bottom)) <= 30 * .pi / 180)
    }
    // Nothing walkable is steeper.
    for slab in level.slabs {
      #expect(slab.normal.y >= cos(30 * .pi / 180))
    }
  }

  /// Along the middle and both edges of every flight and its landings the ground is where
  /// the plan says, and there are 2.2 m of headroom: the way out under the vault included.
  @Test(arguments: [0, 1, 2, 3])
  func stairsHaveHeadroom(quarter: Int) {
    let turn = Layout.quarters[quarter]
    for flight in Circulation.flights {
      let low = Layout.levelHeight(flight.from)
      let high = Layout.levelHeight(flight.from + 1)
      let along: Float = flight.top > flight.bottom ? 1 : -1
      let inset = ActorMetrics.enemyRadius + 0.12
      for v in [
        flight.v.lowerBound + inset, (flight.v.lowerBound + flight.v.upperBound) / 2,
        flight.v.upperBound - inset,
      ] {
        let first = flight.from == 0 ? flight.bottom : -along * Circulation.wingEnd(v)
        let last = along * Circulation.wingEnd(v)
        var feet = low
        for u in stride(from: first, through: last, by: along * 0.1) {
          let p = Circulation.point(turn, u, v, 0)
          let t = simd_clamp((u - flight.bottom) / (flight.top - flight.bottom), 0, 1)
          let expected = lerp(low, high, t)
          #expect(abs(ground(x: p.x, z: p.z, feet: feet) - expected) < 0.01, "\(u), \(v)")
          #expect(
            canStand(
              x: p.x, z: p.z, radius: ActorMetrics.enemyRadius, height: 2.2, feet: feet),
            "blocked on flight \(flight.from) at \(u), \(v)")
          feet = expected
        }
      }
    }
  }

  /// No crack between the slabs of a floor, the bridges and the ends of the wings included.
  @Test(arguments: [1, 2, 3])
  func floorsHaveNoGaps(floor: Int) {
    let y = Layout.levelHeight(floor)
    let edges = Layout.deckRadii(floor)
    for step in 0..<7200 {
      let angle = Float(step) / 7200 * 2 * .pi
      let fromQuarter = remainder(angle, .pi / 2)
      let inWing = abs(fromQuarter) >= Layout.atriumHalfAngle
      let radii =
        inWing
        ? (edges.lowerBound + 0.05)...(edges.upperBound - 0.05)
        : (Circulation.bridge.lowerBound + 0.05)...(Circulation.bridge.upperBound - 0.05)
      for radius in stride(from: radii.lowerBound, through: radii.upperBound, by: 0.5) {
        let p = Layout.ring(angle, radius, y)
        #expect(ground(x: p.x, z: p.z, feet: y) == y, "hole at \(angle), \(radius)")
      }
    }
  }

  /// What is drawn is what is walked on: a drawn face lies on the top of every slab.
  @Test func slabTopsAreDrawn() {
    var faces: [SIMD2<Int32>: [[SIMD3<Float>]]] = [:]
    func key(_ x: Float, _ z: Float) -> SIMD2<Int32> {
      SIMD2(Int32((x / 4).rounded(.down)), Int32((z / 4).rounded(.down)))
    }
    for instance in world.scene.staticInstances
    where instance.transform == matrix_identity_float4x4 {
      let mesh = world.scene.meshes[instance.mesh]
      for start in stride(from: 0, to: mesh.indices.count, by: 3) {
        let v = (0..<3).map { mesh.vertices[Int(mesh.indices[start + $0])] }
        guard v.allSatisfy({ $0.normal.y > 0.8 }) else { continue }
        let p = v.map(\.position)
        let low = key(p.map(\.x).min()!, p.map(\.z).min()!)
        let high = key(p.map(\.x).max()!, p.map(\.z).max()!)
        for x in low.x...high.x {
          for z in low.y...high.y { faces[SIMD2(x, z), default: []].append(p) }
        }
      }
    }
    for slab in level.slabs {
      let middle = slab.corners.reduce(SIMD2<Float>.zero, +) / 4
      for corner in slab.corners + [middle] {
        // A little inside, clear of the edges.
        let p = corner + (middle - corner) * 0.15
        let y = slab.height(x: p.x, z: p.y)
        let drawn = (faces[key(p.x, p.y)] ?? []).contains { t in
          let (a, b, c) = (t[0], t[1], t[2])
          let d = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
          guard abs(d) > 1e-9 else { return false }
          let u = ((b.z - c.z) * (p.x - c.x) + (c.x - b.x) * (p.y - c.z)) / d
          let v = ((c.z - a.z) * (p.x - c.x) + (a.x - c.x) * (p.y - c.z)) / d
          guard u >= -0.01, v >= -0.01, u + v <= 1.01 else { return false }
          // A tread is level, so it strays from the slope by half its rise.
          return abs(u * a.y + v * b.y + (1 - u - v) * c.y - y) < 0.12
        }
        #expect(drawn, "nothing drawn at \(p), \(y)")
      }
    }
  }

  /// Every way off the balconies and roof leads down to open ground.
  @Test func dropsAreOpenAndLandOnClearGround() {
    #expect(UpperFloors.dropAngles.count == 8)
    for floor in 1...3 {
      let y = Layout.levelHeight(floor)
      let edge = Layout.deckRadii(floor).lowerBound
      for angle in UpperFloors.dropAngles {
        for radius in stride(from: edge - 0.1, through: edge + 0.8, by: 0.1) {
          let p = Layout.ring(angle, radius, y)
          #expect(
            !isBlocked(
              x: p.x, z: p.z, radius: ActorMetrics.playerRadius,
              height: ActorMetrics.playerHeight, at: y),
            "in the way of the gap at \(angle), floor \(floor)")
        }
      }
    }
    for angle in UpperFloors.dropAngles {
      for radius in stride(from: Layout.innerRadius - 4.5, to: Layout.innerRadius - 2, by: 0.25) {
        let p = Layout.ring(angle, radius, 0)
        #expect(
          canStand(
            x: p.x, z: p.z, radius: ActorMetrics.playerRadius,
            height: 11), "something under the gap at \(angle)")
      }
    }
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
