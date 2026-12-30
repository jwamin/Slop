import FMCore
import Testing
import simd

struct SlabTests {
  // Rises 1 m over 4 m towards +x.
  private let ramp = Slab(
    top: [SIMD3(0, 1, 0), SIMD3(4, 2, 0), SIMD3(4, 2, 2), SIMD3(0, 1, 2)], thickness: 0.5,
    surface: .stone)

  private let deck = Slab(
    corners: [SIMD2(4, 0), SIMD2(8, 0), SIMD2(8, 2), SIMD2(4, 2)], top: 2, thickness: 0.3,
    surface: .metal)

  @Test func heightFollowsThePlane() {
    #expect(ramp.height(x: 0, z: 0) == 1)
    #expect(abs(ramp.height(x: 2, z: 1.5) - 1.5) < 1e-6)
    #expect(abs(ramp.height(x: 8, z: 9) - 3) < 1e-6)
    #expect(deck.height(x: 5, z: 1) == 2)
    #expect(simd_distance(ramp.normal, simd_normalize(SIMD3(-0.25, 1, 0))) < 1e-6)
    #expect(ramp.isWalkable)
  }

  @Test func eitherWindingGivesTheSameShape() {
    let reversed = Slab(
      top: [SIMD3(0, 1, 2), SIMD3(4, 2, 2), SIMD3(4, 2, 0), SIMD3(0, 1, 0)], thickness: 0.5,
      surface: .stone)
    for slab in [ramp, reversed] {
      #expect(slab.contains(x: 2, z: 1))
      #expect(!slab.contains(x: 2, z: 2.01))
      #expect(!slab.contains(x: -0.01, z: 1))
      #expect(abs(slab.height(x: 1, z: 1) - 1.25) < 1e-6)
      #expect(slab.minimum == SIMD2(0, 0) && slab.maximum == SIMD2(4, 2))
    }
  }

  @Test func sharedEdgesBelongToBothSides() {
    for z: Float in [0, 0.7, 2] {
      #expect(ramp.contains(x: 4, z: z) && deck.contains(x: 4, z: z))
    }
    // Two wedges of a ring meeting along a slanted line far from the origin.
    func point(_ angle: Float, _ radius: Float) -> SIMD2<Float> {
      SIMD2(radius * sin(angle), 60 - radius * cos(angle))
    }
    func wedge(_ a: Float, _ b: Float) -> Slab {
      Slab(
        corners: [point(a, 63), point(b, 63), point(b, 79), point(a, 79)], top: 7.4,
        thickness: 0.5, surface: .stone)
    }
    let first = wedge(0.5, 0.6)
    let second = wedge(0.6, 0.7)
    for i in 0...1000 {
      let p = point(0.6, 63 + Float(i) * 0.016)
      #expect(first.contains(x: p.x, z: p.y) && second.contains(x: p.x, z: p.y))
    }
  }

  @Test func closestPointLiesOnTheOutline() {
    #expect(ramp.closestPoint(x: 2, z: 1) == SIMD2(2, 1))
    #expect(ramp.closestPoint(x: 2, z: 5) == SIMD2(2, 2))
    #expect(ramp.closestPoint(x: -3, z: -1) == SIMD2(0, 0))
  }

  @Test func supportReachesOneStepUp() {
    #expect(ActorMetrics.stepHeight == 0.35)
    #expect(deck.support(x: 5, z: 1, feet: 1.7) == 2)
    #expect(deck.support(x: 5, z: 1, feet: 9) == 2)
    #expect(deck.support(x: 5, z: 1, feet: 1.6) == nil)
    #expect(deck.support(x: 3, z: 1, feet: 2) == nil)
    let wall = Slab(
      top: [SIMD3(0, 0, 0), SIMD3(1, 3, 0), SIMD3(1, 3, 1), SIMD3(0, 0, 1)], thickness: 1,
      surface: .glass)
    #expect(!wall.isWalkable)
    #expect(wall.support(x: 0.5, z: 0.5, feet: 5) == nil)
  }

  @Test func aSlabNarrowerThanAFloorIsSolidButNotGround() {
    #expect(Slab.narrowestFloor == 0.3)
    func strip(_ width: Float, yaw: Float, top: Float = 2) -> Slab {
      let along = SIMD2(cos(yaw), sin(yaw)) * 4
      let across = SIMD2(-sin(yaw), cos(yaw)) * width
      let start = SIMD2<Float>(70, -90)
      return Slab(
        corners: [start, start + along, start + along + across, start + across], top: top,
        thickness: 1, surface: .glass)
    }
    for yaw: Float in [0, 0.4, 1.1, 2.5] {
      #expect(!strip(0.1, yaw: yaw).isWalkable)
      #expect(!strip(0.29, yaw: yaw).isWalkable)
      #expect(strip(0.3, yaw: yaw).isWalkable)
    }

    let rail = strip(0.1, yaw: 0)
    #expect(rail.support(x: 72, z: -89.95, feet: 2) == nil)
    #expect(rail.obstructs(x: 72, z: -89.95, radius: 0.35, feet: 0, height: 1.8))
    let level = LevelData(
      terrain: Heightfield(
        origin: SIMD2(-100, -100), cellSize: 200, columns: 2, rows: 2, heights: [0, 0, 0, 0]),
      waterLevel: -1, slabs: [rail], playerSpawn: SpawnPoint(position: .zero))
    #expect(level.groundHeight(x: 72, z: -89.95, feet: 2) == 0)
    #expect(level.groundHeight(x: 72, z: -89.95, feet: 9) == 0)
  }

  @Test func obstructsSidesAndHeadsButNotSteps() {
    func blocks(_ slab: Slab, x: Float, feet: Float) -> Bool {
      slab.obstructs(x: x, z: 1, radius: 0.35, feet: feet, height: 1.8)
    }
    // Its side, from a floor below.
    #expect(blocks(deck, x: 8.2, feet: 1))
    #expect(!blocks(deck, x: 8.4, feet: 1))
    // A step up, standing on it, and walking under it.
    #expect(!blocks(deck, x: 8.2, feet: 1.7))
    #expect(!blocks(deck, x: 6, feet: 2))
    #expect(!blocks(deck, x: 6, feet: -0.2))
    // Its underside is at 1.7: too low for a head from 0.
    #expect(blocks(deck, x: 6, feet: 0))
    // The low end of the ramp is walked onto, and the high end is a wall from the floor.
    #expect(!blocks(ramp, x: -0.2, feet: 1))
    #expect(blocks(ramp, x: 4.2, feet: 1))
  }

  @Test func groundIsTheHighestSurfaceWithinAStep() {
    let terrain = Heightfield(
      origin: SIMD2(-10, -10), cellSize: 20, columns: 2, rows: 2, heights: [0, 0, 0, 0])
    let roof = Slab(
      corners: [SIMD2(4, 0), SIMD2(8, 0), SIMD2(8, 2), SIMD2(4, 2)], top: 6, thickness: 0.3,
      surface: .metal)
    let level = LevelData(
      terrain: terrain, waterLevel: -1, slabs: [deck, roof],
      playerSpawn: SpawnPoint(position: .zero))
    #expect(level.groundHeight(x: 5, z: 1, feet: 0) == 0)
    #expect(level.groundHeight(x: 5, z: 1, feet: 1.7) == 2)
    #expect(level.groundHeight(x: 5, z: 1, feet: 4) == 2)
    #expect(level.groundHeight(x: 5, z: 1, feet: 6) == 6)
    #expect(level.groundHeight(x: 9, z: 1, feet: 6) == 0)
    // Terrain is ground however far above the feet it is.
    #expect(level.groundHeight(x: 9, z: 1, feet: -5) == 0)
  }

  // A 30 degree flight from the ground at x = 0 up to a deck 3.8 m above it.
  private static let top: Float = 3.8
  private static let run = top / tan(30 * .pi / 180)

  private static func strip(
    _ from: Float, _ to: Float, _ low: Float, _ high: Float
  ) -> Slab {
    Slab(
      top: [SIMD3(from, low, 0), SIMD3(to, high, 0), SIMD3(to, high, 2), SIMD3(from, low, 2)],
      thickness: 0.5, surface: .stone)
  }

  private static func stairwell(extra: [Slab] = []) -> LevelData {
    LevelData(
      terrain: Heightfield(
        origin: SIMD2(-10, -10), cellSize: 30, columns: 2, rows: 2, heights: [0, 0, 0, 0]),
      waterLevel: -1,
      slabs: [strip(0, run, 0, top), strip(run, run + 4, top, top)] + extra,
      playerSpawn: SpawnPoint(position: .zero))
  }

  /// Walks an enemy along the middle of the flight as `Conventions` says, and returns the
  /// feet height it ends at, or `nil` if it was stopped or would have fallen.
  private func walk(_ level: LevelData, from: Float, to: Float, feet: Float) -> Float? {
    var feet = feet
    let steps = Int((abs(to - from) / 0.05).rounded(.up))
    for i in 1...steps {
      let x = lerp(from, to, Float(i) / Float(steps))
      let ground = level.groundHeight(x: x, z: 1, feet: feet)
      if ground < feet - ActorMetrics.stepHeight { return nil }
      let isBlocked = level.slabs.contains {
        $0.obstructs(
          x: x, z: 1, radius: ActorMetrics.enemyRadius, feet: ground,
          height: ActorMetrics.enemyHeight)
      }
      if isBlocked { return nil }
      feet = ground
    }
    return feet
  }

  @Test func aThirtyDegreeFlightIsWalkedBothWays() {
    let level = Self.stairwell()
    let end = Self.run + 2
    #expect(walk(level, from: -2, to: end, feet: 0) == Self.top)
    #expect(walk(level, from: end, to: -2, feet: Self.top) == 0)
  }

  @Test func aDeckOpeningNeedsHeadroomAtItsEdge() {
    // The deck beyond the opening reaches over the foot of the flight as far as `edge`. Its
    // underside is at 3.3, so 2.2 m of headroom ends where the flight is 1.1 high.
    let edge = 1.1 / tan(30 * Float.pi / 180)
    let deck = Self.strip(-4, edge, Self.top, Self.top)
    let level = Self.stairwell(extra: [deck])
    let end = Self.run + 2
    #expect(walk(level, from: -2, to: end, feet: 0) == Self.top)
    #expect(walk(level, from: end, to: -2, feet: Self.top) == 0)

    // Too small an opening stops heads on the way up and on the way down.
    let low = Self.stairwell(extra: [Self.strip(-4, 3.5, Self.top, Self.top)])
    #expect(walk(low, from: -2, to: end, feet: 0) == nil)
    #expect(walk(low, from: end, to: -2, feet: Self.top) == nil)

    func blocks(x: Float, feet: Float) -> Bool {
      deck.obstructs(x: x, z: 1, radius: 0.5, feet: feet, height: 1.8)
    }
    #expect(blocks(x: edge + 0.49, feet: 1.55))
    #expect(!blocks(x: edge + 0.51, feet: 1.55))
    #expect(!blocks(x: edge + 0.49, feet: 1.45))
  }
}
