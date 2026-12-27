import FMCore
import simd

/// The beach all round the island, the forecourt and the atria.
enum Outdoors {
  private static let floorY = Layout.floorY
  /// The walk from the beach to each atrium, between these distances from the centre.
  private static let walk: ClosedRange<Float> = 82.5...105

  static func build(
    _ scene: inout SceneBuilder, terrain: Terrain, plants: Vegetation,
    generator: inout SeededGenerator, seed: UInt64
  ) {
    boardwalks(&scene, terrain: terrain)
    palmsAndRocks(&scene, terrain: terrain, plants: plants, generator: &generator, seed: seed)
    duneGrass(&scene, terrain: terrain, generator: &generator, seed: seed)
    forecourt(&scene, plants: plants)
    atriumFittings(&scene, plants: plants)
  }

  static func ground(_ terrain: Terrain, _ x: Float, _ z: Float) -> SIMD3<Float> {
    SIMD3(x, terrain.heightfield.height(x: x, z: z), z)
  }

  static func tuft(
    _ scene: inout SceneBuilder, at base: SIMD3<Float>, generator: inout SeededGenerator,
    material: Material = .grassBlade
  ) {
    for _ in 0..<7 {
      let angle = generator.float(in: 0...6.28)
      let out = SIMD3(cos(angle), 0, sin(angle))
      let side = SIMD3(-sin(angle), 0, cos(angle)) * 0.035
      let root = base + out * generator.float(in: 0...0.18)
      let tip =
        root + out * generator.float(in: 0.05...0.25)
        + SIMD3(0, generator.float(in: 0.25...0.6), 0)
      scene[material].triangle(root - side, root + side, tip, outward: out + SIMD3(0, 1, 0))
    }
  }

  /// How far a point is from the middle of the nearest boardwalk, sideways, in metres.
  private static func besideWalk(_ p: SIMD3<Float>) -> Float {
    let offset = SIMD2(p.x, p.z) - Layout.ringCenter
    return min(abs(offset.x), abs(offset.y))
  }

  private static func isNearSpawn(_ p: SIMD3<Float>, within distance: Float) -> Bool {
    Layout.enemySpawns.contains { simd_distance($0, SIMD2(p.x, p.z)) < distance }
  }

  private static func boardwalks(_ scene: inout SceneBuilder, terrain: Terrain) {
    let center = Layout.ringCenter
    let (near, far) = (walk.lowerBound, walk.upperBound)
    // Boardwalks from the sand to the four entrances, lying on the terrain triangles.
    let strips: [(ClosedRange<Float>, ClosedRange<Float>)] = [
      (center.x - 3...center.x + 3, center.y - far...center.y - near),
      (center.x - 3...center.x + 3, center.y + near...center.y + far),
      (center.x - far...center.x - near, center.y - 3...center.y + 3),
      (center.x + near...center.x + far, center.y - 3...center.y + 3),
    ]
    for (x, z) in strips {
      terrain.addOverlay(.timber, x: x, z: z, lift: 0.018, to: &scene)
    }
    for turn in Layout.quarters {
      let along = SIMD3(cos(turn), 0, sin(turn))
      for radius in stride(from: Float(88.5), through: 103.5, by: 5) {
        for side: Float in [-3.4, 3.4] {
          let p = Layout.ring(turn, radius, 0) + along * side
          let base = ground(terrain, p.x, p.z)
          scene.pillar(.frame, base: base, radius: 0.09, height: 1, surface: .metal, sides: 8)
          scene[.lamp].ellipsoid(
            center: base + SIMD3(0, 1.08, 0), radii: SIMD3(repeating: 0.11), sides: 8, stacks: 5)
        }
      }
    }
  }

  private static func palmsAndRocks(
    _ scene: inout SceneBuilder, terrain: Terrain, plants: Vegetation,
    generator: inout SeededGenerator, seed: UInt64
  ) {
    // The northern beach, where the match starts, is arranged by hand.
    let palms: [(Float, Float)] = [
      (-45, -38), (-37, -33), (-26, -40), (-15, -31), (14, -33), (23, -40), (36, -31), (47, -37),
    ]
    for (x, z) in palms {
      plants.palm(
        &scene, at: ground(terrain, x, z), yaw: generator.float(in: 0...6.28),
        scale: generator.float(in: 0.85...1.2))
    }
    let rocks: [(Float, Float, Float)] = [
      (-19, -44, 1.9), (-16.6, -45.5, 1), (21, -46, 1.5), (31, -51, 2.6), (34, -48, 1.3),
      (-38, -50, 2.2), (-52, -44, 3), (53, -47, 3.2), (-11, -36, 0.9), (12, -41, 1),
    ]
    for (index, rock) in rocks.enumerated() {
      plants.rock(
        &scene, at: ground(terrain, rock.0, rock.1), variant: index,
        yaw: generator.float(in: 0...6.28), size: rock.2)
    }
    // Round the rest of the coast, loose groups of both.
    let north: Float = 0.55
    for i in 0..<80 {
      let angle = north + (Float(i) + generator.float(in: 0...0.9)) / 80 * (2 * .pi - 2 * north)
      let shore = Terrain.shoreRadius(angle, seed: seed)
      let radius = generator.float(in: 89...(shore - 8))
      let p = Layout.ring(angle, radius, 0)
      if besideWalk(p) > 6, !isNearSpawn(p, within: 3.5) {
        plants.palm(
          &scene, at: ground(terrain, p.x, p.z), yaw: generator.float(in: 0...6.28),
          scale: generator.float(in: 0.8...1.25))
      }
    }
    for i in 0..<56 {
      let angle = north + (Float(i) + generator.float(in: 0...0.9)) / 56 * (2 * .pi - 2 * north)
      let shore = Terrain.shoreRadius(angle, seed: seed)
      let radius = shore + generator.float(in: -9...1)
      let size = generator.float(in: 0.8...3.2)
      let p = Layout.ring(angle, radius, 0)
      if besideWalk(p) > 7, !isNearSpawn(p, within: size + 2.5) {
        plants.rock(
          &scene, at: ground(terrain, p.x, p.z), variant: i, yaw: generator.float(in: 0...6.28),
          size: size)
      }
    }
  }

  /// Small stones at the waterline and dune grass behind the beach.
  private static func duneGrass(
    _ scene: inout SceneBuilder, terrain: Terrain, generator: inout SeededGenerator, seed: UInt64
  ) {
    for i in 0..<380 {
      let angle = generator.float(in: 0...(2 * .pi))
      let radius = Terrain.shoreRadius(angle, seed: seed) + generator.float(in: -3...1)
      let p = Layout.ring(angle, radius, 0)
      if besideWalk(p) > 4 {
        scene[.rock].ellipsoid(
          center: ground(terrain, p.x, p.z),
          radii: SIMD3(0.16, 0.08, 0.12) * generator.float(in: 0.5...1.4), sides: 6, stacks: 4,
          rotation: .yaw(Float(i)))
      }
    }
    // A line of tufts softens where the sand meets the grass, and more thin out down the beach.
    for i in 0..<2600 {
      let angle = generator.float(in: 0...(2 * .pi))
      let radius =
        i < 800 ? generator.float(in: 85.5...88.5) : generator.float(in: 86...99)
      let p = Layout.ring(angle, radius, 0)
      if besideWalk(p) > 4.5 {
        tuft(&scene, at: ground(terrain, p.x, p.z), generator: &generator)
      }
    }
  }

  private static func forecourt(_ scene: inout SceneBuilder, plants: Vegetation) {
    // The paved apron, 1.2 cm above the flat ground in front of the facade, and a strip of
    // lawn whose round edge hides where the terrain turns to sand.
    annulus(
      &scene, .paving, radii: (Layout.outerRadius + 0.5)...(Layout.outerRadius + 4),
      y: floorY + 0.012)
    annulus(
      &scene, .grass, radii: (Layout.outerRadius + 4)...(Layout.outerRadius + 6.4),
      y: floorY + 0.008)
    for (quarter, turn) in Layout.quarters.enumerated() {
      // Low planters along the sea front give cover, in bays without a door or on the column
      // line between two doors.
      for (index, offset) in [Float(-7), -5, -3, -1.5, 1.5, 3, 5].enumerated() {
        let angle = turn + offset * Layout.bayAngle
        planter(
          &scene, plants: plants, base: Layout.ring(angle, 82, floorY), halfWidth: 1.7,
          yaw: Layout.tangentYaw(angle), seed: quarter * 7 + index)
      }
      for sign: Float in [-1, 1] {
        let base = Layout.ring(turn + sign * 0.075, 81.3, floorY)
        scene.pillar(.steel, base: base, radius: 0.16, height: 5.5, surface: .metal)
        scene[.lamp].torus(
          center: base + SIMD3(0, 5.6, 0), radius: 0.45, thickness: 0.06, segments: 20, sides: 6)
        scene.light(
          base + SIMD3(0, 5.3, 0), InkColor(c: 19, m: 0, y: 0, k: 0).linear, radius: 10,
          intensity: 5)
      }
    }
  }

  /// A flat band all the way round the ring, or through `angles` of it.
  static func annulus(
    _ scene: inout SceneBuilder, _ material: Material, angles: ClosedRange<Float> = 0...(2 * .pi),
    radii: ClosedRange<Float>, y: Float
  ) {
    let span = angles.upperBound - angles.lowerBound
    let count = max(1, Int((span * 36).rounded(.up)))
    for i in 0..<count {
      let a = angles.lowerBound + span * Float(i) / Float(count)
      let b = angles.lowerBound + span * Float(i + 1) / Float(count)
      scene[material].quad(
        Layout.ring(a, radii.lowerBound, y), Layout.ring(b, radii.lowerBound, y),
        Layout.ring(b, radii.upperBound, y), Layout.ring(a, radii.upperBound, y),
        outward: SIMD3(0, 1, 0))
    }
  }

  static func planter(
    _ scene: inout SceneBuilder, plants: Vegetation, base: SIMD3<Float>, halfWidth: Float,
    yaw: Float, seed: Int
  ) {
    scene.block(
      .shell, center: base + SIMD3(0, 0.35, 0), half: SIMD3(halfWidth, 0.35, 0.65), yaw: yaw,
      bevel: 0.14, surface: .stone)
    scene[.soil].box(
      center: base + SIMD3(0, 0.7, 0), half: SIMD3(halfWidth - 0.18, 0.02, 0.48),
      rotation: .yaw(yaw))
    let along = simd_quatf.yaw(yaw).act(SIMD3(1, 0, 0))
    let count = max(2, Int(halfWidth * 1.8))
    for i in 0..<count {
      let offset = (Float(i) + 0.5) / Float(count) * 2 - 1
      plants.shrub(
        &scene, at: base + along * (offset * (halfWidth - 0.45)) + SIMD3(0, 0.55, 0),
        variant: seed + i, scale: 0.8, flowering: (seed + i) % 3 == 0)
    }
  }

  /// Planting and a reception desk in each glass hall, clear of the line between its doors.
  private static func atriumFittings(_ scene: inout SceneBuilder, plants: Vegetation) {
    for turn in Layout.quarters {
      for (offset, radius) in [(-0.11, 75), (0.11, 75), (0.11, 66)] as [(Float, Float)] {
        let angle = turn + offset
        let base = Layout.ring(angle, radius, floorY)
        planter(
          &scene, plants: plants, base: base, halfWidth: 1.5, yaw: Layout.tangentYaw(angle),
          seed: Int(radius))
        // Low enough to stay under the landings.
        plants.tree(&scene, at: base + SIMD3(0, 0.65, 0), yaw: offset * 20, scale: 0.7)
      }
      let angle = turn - 0.11
      let yaw = Layout.tangentYaw(angle)
      let base = Layout.ring(angle, 66, floorY)
      scene.block(
        .shell, center: base + SIMD3(0, 0.55, 0), half: SIMD3(2.2, 0.55, 0.5), yaw: yaw,
        bevel: 0.2, surface: .stone)
      scene[.timber].box(
        center: base + SIMD3(0, 1.14, 0), half: SIMD3(2.3, 0.04, 0.58), bevel: 0.02,
        rotation: .yaw(yaw))
      scene[.lamp].box(
        center: base + SIMD3(0, 0.12, 0), half: SIMD3(2.21, 0.03, 0.51), rotation: .yaw(yaw))
    }
  }
}
