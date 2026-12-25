import FMCore
import simd

/// The beach, forecourt and courtyard garden.
enum Outdoors {
  private static let floorY = Layout.floorY

  static func build(
    _ scene: inout SceneBuilder, terrain: Terrain, plants: Vegetation,
    generator: inout SeededGenerator, seed: UInt64
  ) {
    beach(&scene, terrain: terrain, plants: plants, generator: &generator, seed: seed)
    forecourt(&scene, plants: plants)
    atriumFittings(&scene, plants: plants)
    courtyard(&scene, plants: plants, generator: &generator)
    ridge(&scene, terrain: terrain, plants: plants, generator: &generator)
  }

  private static func ground(_ terrain: Terrain, _ x: Float, _ z: Float) -> SIMD3<Float> {
    SIMD3(x, terrain.heightfield.height(x: x, z: z), z)
  }

  private static func tuft(
    _ scene: inout SceneBuilder, at base: SIMD3<Float>, generator: inout SeededGenerator
  ) {
    for _ in 0..<7 {
      let angle = generator.float(in: 0...6.28)
      let out = SIMD3(cos(angle), 0, sin(angle))
      let side = SIMD3(-sin(angle), 0, cos(angle)) * 0.035
      let root = base + out * generator.float(in: 0...0.18)
      let tip =
        root + out * generator.float(in: 0.05...0.25)
        + SIMD3(0, generator.float(in: 0.25...0.6), 0)
      scene[.grassBlade].triangle(root - side, root + side, tip, outward: out + SIMD3(0, 1, 0))
    }
  }

  private static func beach(
    _ scene: inout SceneBuilder, terrain: Terrain, plants: Vegetation,
    generator: inout SeededGenerator, seed: UInt64
  ) {
    // Boardwalk from the sand up to the main entrance, lying on the terrain triangles.
    terrain.addOverlay(.timber, x: -3...3, z: -45 ... -22.5, lift: 0.018, to: &scene)
    for z in stride(from: Float(-43.5), through: -28.5, by: 5) {
      for x: Float in [-3.4, 3.4] {
        let base = ground(terrain, x, z)
        scene.pillar(.frame, base: base, radius: 0.09, height: 1, surface: .metal, sides: 8)
        scene[.lamp].ellipsoid(
          center: base + SIMD3(0, 1.08, 0), radii: SIMD3(repeating: 0.11), sides: 8, stacks: 5)
      }
    }

    let palms: [(Float, Float)] = [
      (-45, -38), (-37, -33), (-26, -40), (-15, -31), (14, -33), (23, -40), (36, -31), (47, -37),
      (-59, -18), (-62, 4), (-56, 24), (58, -20), (63, 2), (55, 26),
    ]
    for (x, z) in palms {
      plants.palm(
        &scene, at: ground(terrain, x, z), yaw: generator.float(in: 0...6.28),
        scale: generator.float(in: 0.85...1.2))
    }

    let rocks: [(Float, Float, Float)] = [
      (-19, -44, 1.9), (-16.6, -45.5, 1), (21, -46, 1.5), (31, -51, 2.6), (34, -48, 1.3),
      (-38, -50, 2.2), (-52, -44, 3), (53, -47, 3.2), (-11, -36, 0.9), (12, -41, 1),
      (-68, -28, 3.4), (68, -30, 3),
    ]
    for (index, rock) in rocks.enumerated() {
      plants.rock(
        &scene, at: ground(terrain, rock.0, rock.1), variant: index,
        yaw: generator.float(in: 0...6.28), size: rock.2)
    }

    // Small stones and dune grass, scattered clear of the boardwalk.
    for i in 0..<70 {
      let x = generator.float(in: -60...60)
      let z = Terrain.shoreZ(x: x, seed: seed) + generator.float(in: -1...3)
      if abs(x) > 4 {
        scene[.rock].ellipsoid(
          center: ground(terrain, x, z),
          radii: SIMD3(0.16, 0.08, 0.12) * generator.float(in: 0.5...1.4), sides: 6, stacks: 4,
          rotation: .yaw(Float(i)))
      }
    }
    // Extra tufts soften the line where the sand meets the grass.
    for i in 0..<120 {
      let x = -60 + Float(i) + generator.float(in: -0.5...0.5)
      if abs(x) > 4.5 {
        tuft(
          &scene, at: ground(terrain, x, generator.float(in: -28.5 ... -25.5)),
          generator: &generator)
      }
    }
    for _ in 0..<420 {
      let x = generator.float(in: -62...62)
      let z = generator.float(in: -40 ... -23)
      if abs(x) > 4.5 {
        tuft(&scene, at: ground(terrain, x, z), generator: &generator)
      }
    }
  }

  private static func forecourt(_ scene: inout SceneBuilder, plants: Vegetation) {
    // The paved apron, 1.2 cm above the flat ground in front of the facade.
    let y = floorY + 0.012
    let edge = Layout.halfAngle + 0.04
    let count = 48
    for i in 0..<count {
      let a = -edge + Float(i) / Float(count) * 2 * edge
      let b = a + 2 * edge / Float(count)
      scene[.paving].quad(
        Layout.ring(a, Layout.outerRadius + 0.5, y), Layout.ring(b, Layout.outerRadius + 0.5, y),
        Layout.ring(b, Layout.outerRadius + 4, y), Layout.ring(a, Layout.outerRadius + 4, y),
        outward: SIMD3(0, 1, 0))
    }
    // Low planters along the sea front give cover; the gaps line up with the doors.
    // In the middle of bays without a door, or on the column line between two doors.
    for (bay, place) in [(0, 0.5), (2, 0.5), (4, 0), (7, 0), (8, 0.5), (10, 0.5)]
      as [(Int, Float)]
    {
      let angle = Layout.bayStart(bay) + place * Layout.bayAngle
      let yaw = Layout.tangentYaw(angle)
      let base = Layout.ring(angle, 82, floorY)
      planter(&scene, plants: plants, base: base, halfWidth: 1.7, yaw: yaw, seed: bay)
    }
    for sign: Float in [-1, 1] {
      let base = Layout.ring(sign * 0.075, 81.3, floorY)
      scene.pillar(.steel, base: base, radius: 0.16, height: 5.5, surface: .metal)
      scene[.lamp].torus(
        center: base + SIMD3(0, 5.6, 0), radius: 0.45, thickness: 0.06, segments: 20, sides: 6)
      scene.light(base + SIMD3(0, 5.3, 0), SIMD3(0.6, 0.82, 1), radius: 10, intensity: 5)
    }
  }

  private static func planter(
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

  private static func courtyard(
    _ scene: inout SceneBuilder, plants: Vegetation, generator: inout SeededGenerator
  ) {
    paths(&scene)
    sculpture(&scene)

    // Raised beds between the paths.
    let beds: [(angle: Float, radius: Float, half: Float)] = [
      (-0.3, 55, 3), (0.3, 55, 3), (-0.1, 47, 1.8), (0.1, 47, 1.8), (-0.42, 46, 2.5),
      (0.42, 46, 2.5),
    ]
    for (index, bed) in beds.enumerated() {
      planter(
        &scene, plants: plants, base: Layout.ring(bed.angle, bed.radius, floorY),
        halfWidth: bed.half, yaw: Layout.tangentYaw(bed.angle), seed: index)
    }

    let trees: [(Float, Float)] = [
      (-0.48, 57), (-0.19, 56), (0.2, 57), (0.49, 56), (-0.33, 49), (0.32, 48), (-0.5, 38),
      (-0.22, 40), (0.23, 39), (0.5, 40), (-0.4, 29), (0.41, 30), (-0.1, 23), (0.11, 22),
      (-0.7, 34), (0.72, 33),
    ]
    for (angle, radius) in trees {
      plants.tree(
        &scene, at: Layout.ring(angle, radius, floorY), yaw: generator.float(in: 0...6.28),
        scale: generator.float(in: 0.9...1.3))
    }

    // Undergrowth clustered round each tree.
    for (angle, radius) in trees {
      let center = Layout.ring(angle, radius, floorY)
      for i in 0..<5 {
        let turn = generator.float(in: 0...6.28)
        let away = generator.float(in: 0.9...2.2)
        plants.shrub(
          &scene, at: center + SIMD3(cos(turn) * away, -0.1, sin(turn) * away), variant: i,
          scale: generator.float(in: 0.6...1), flowering: i == 0)
      }
    }
    for _ in 0..<450 {
      let angle = generator.float(in: -0.65...0.65)
      let radius = generator.float(in: 24...59)
      let onPath =
        [52, 36].contains { abs(radius - Float($0)) < 1.8 }
        || [-0.2, 0, 0.2].contains { abs(angle - Float($0)) * radius < 1.8 }
      if !onPath {
        tuft(&scene, at: Layout.ring(angle, radius, floorY), generator: &generator)
      }
    }
  }

  /// Trees along the southern ridge. They are beyond the fighting, so only trunks collide.
  private static func ridge(
    _ scene: inout SceneBuilder, terrain: Terrain, plants: Vegetation,
    generator: inout SeededGenerator
  ) {
    for i in 0..<34 {
      let x = -50 + Float(i) * 3 + generator.float(in: -1.2...1.2)
      let z = 62 + generator.float(in: -7...6)
      plants.tree(
        &scene, at: ground(terrain, x, z) - SIMD3(0, 0.15, 0),
        yaw: generator.float(in: 0...6.28), scale: generator.float(in: 0.9...1.5))
    }
  }

  /// Planting and a reception desk in the glass hall, clear of the line between its doors.
  private static func atriumFittings(_ scene: inout SceneBuilder, plants: Vegetation) {
    for (angle, radius) in [(-0.11, 75), (0.11, 75), (0.11, 66)] as [(Float, Float)] {
      let yaw = Layout.tangentYaw(angle)
      let base = Layout.ring(angle, radius, floorY)
      planter(&scene, plants: plants, base: base, halfWidth: 1.5, yaw: yaw, seed: Int(radius))
      plants.tree(&scene, at: base + SIMD3(0, 0.65, 0), yaw: angle * 20, scale: 0.8)
    }
    let angle: Float = -0.11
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

  private static func paths(_ scene: inout SceneBuilder) {
    func strip(angles: ClosedRange<Float>, radii: ClosedRange<Float>, y: Float) {
      let count = max(1, Int(((angles.upperBound - angles.lowerBound) / 0.03).rounded(.up)))
      let step = (angles.upperBound - angles.lowerBound) / Float(count)
      for i in 0..<count {
        let a = angles.lowerBound + Float(i) * step
        scene[.path].quad(
          Layout.ring(a, radii.lowerBound, y), Layout.ring(a + step, radii.lowerBound, y),
          Layout.ring(a + step, radii.upperBound, y), Layout.ring(a, radii.upperBound, y),
          outward: SIMD3(0, 1, 0))
      }
    }
    // Arc and radial paths sit at different heights so their crossings do not fight.
    strip(angles: -0.6...0.6, radii: 50.8...53.2, y: floorY + 0.012)
    strip(angles: -0.6...0.6, radii: 35...37, y: floorY + 0.012)
    for angle: Float in [-0.2, 0, 0.2] {
      let half: Float = angle == 0 ? 0.03 : 0.019
      strip(angles: (angle - half)...(angle + half), radii: 27...62.4, y: floorY + 0.018)
    }
  }

  /// The courtyard landmark: two interlocked rings over a round stone basin.
  private static func sculpture(_ scene: inout SceneBuilder) {
    let base = Layout.ring(0, 40, floorY)
    scene.pillar(.rock, base: base, radius: 2.6, height: 0.55, surface: .stone, sides: 28)
    scene[.steel].torus(
      center: base + SIMD3(0, 0.56, 0), radius: 2.45, thickness: 0.12, segments: 40)
    scene[.solar].tube(
      from: base + SIMD3(0, 0.55, 0), to: base + SIMD3(0, 0.57, 0), radius: 2.3, sides: 28)
    scene[.steel].torus(
      center: base + SIMD3(0, 3.1, 0), radius: 2.1, thickness: 0.2,
      rotation: .yaw(0.5) * .pitch(1.25), segments: 48, sides: 10)
    scene[.shell].torus(
      center: base + SIMD3(0, 3.1, 0), radius: 1.45, thickness: 0.13,
      rotation: .yaw(-0.7) * .pitch(1.9), segments: 40, sides: 10)
    scene[.lamp].ellipsoid(center: base + SIMD3(0, 3.1, 0), radii: SIMD3(repeating: 0.34))
    scene[.frame].tube(
      from: base + SIMD3(0, 0.55, 0), to: base + SIMD3(0, 1.1, 0), radius: 0.35,
      endRadius: 0.16)
    scene.light(base + SIMD3(0, 3.1, 0), SIMD3(0.55, 0.85, 1), radius: 9, intensity: 6)
  }
}
