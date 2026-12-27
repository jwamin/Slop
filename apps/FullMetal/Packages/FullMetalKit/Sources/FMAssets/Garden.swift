import FMCore
import simd

/// The garden inside the ring: looping and radial walks, a pond with the sculpture in it, a
/// round glass pavilion, orchards, groves and meadow.
enum Garden {
  private static let floorY = Layout.floorY
  /// Middle distance and half width of the walks that go all the way round.
  private static let loops: [(radius: Float, half: Float)] = [(15.2, 1.7), (34, 1.3), (56, 1.5)]
  /// The winding walk: its mean distance, swing, bends and half width.
  private static let winding = (radius: Float(24.5), swing: Float(3), bends: Float(6))
  /// The radial walks, an eighth of a turn apart. Those at the quarters lead to the atria.
  private static let radials = 8
  private static let radialEnd: Float = 62.6

  static func build(
    _ scene: inout SceneBuilder, plants: Vegetation, generator: inout SeededGenerator
  ) {
    lawns(&scene)
    paths(&scene)
    pond(&scene, plants: plants, generator: &generator)
    sculpture(&scene)
    pavilion(&scene)
    orchards(&scene, plants: plants, generator: &generator)
    groves(&scene, plants: plants, generator: &generator)
    meadow(&scene, plants: plants, generator: &generator)
  }

  private static func windingRadius(_ angle: Float) -> Float {
    winding.radius + winding.swing * sin(angle * winding.bends)
  }

  private static func radialHalfWidth(_ index: Int) -> Float { index % 2 == 0 ? 1.7 : 1.0 }

  /// How far a point of the garden is from the edge of the nearest walk; negative on one.
  private static func clearance(angle: Float, radius: Float) -> Float {
    var result = loops.map { abs(radius - $0.radius) - $0.half }.min() ?? .infinity
    result = min(result, abs(radius - windingRadius(angle)) - 0.9)
    for index in 0..<radials {
      let turn = angle - Float(index) / Float(radials) * 2 * .pi
      if cos(turn) > 0, radius > loops[0].radius {
        result = min(result, abs(sin(turn)) * radius - radialHalfWidth(index))
      }
    }
    return result
  }

  /// Whether something `reach` across may stand here: off the walks and clear of the pavilion
  /// and the places where enemies appear.
  private static func isFree(angle: Float, radius: Float, reach: Float) -> Bool {
    let p = Layout.ring(angle, radius, 0)
    let flat = SIMD2(p.x, p.z)
    let pavilion = Layout.ring(Layout.pavilionAngle, Layout.pavilionDistance, 0)
    return clearance(angle: angle, radius: radius) > reach
      && simd_distance(flat, SIMD2(pavilion.x, pavilion.z)) > Layout.pavilionRadius + 3.5 + reach
      && Layout.enemySpawns.allSatisfy { simd_distance($0, flat) > 2 + reach }
      && UpperFloors.dropAngles.allSatisfy {
        // Clear ground to land on under each way down from the balconies and roof.
        let drop = Layout.ring($0, Layout.innerRadius - 2.5, 0)
        return simd_distance(SIMD2(drop.x, drop.z), flat) > 2.5 + reach
      }
  }

  /// Longer, lighter meadow in alternate plots, their edges under the walks.
  private static func lawns(_ scene: inout SceneBuilder) {
    let eighth = 2 * Float.pi / Float(radials)
    for sector in 0..<radials {
      let start = Float(sector) * eighth
      let band = sector % 2 == 0 ? loops[1].radius...loops[2].radius : 17...loops[1].radius
      Outdoors.annulus(
        &scene, .meadow, angles: start...(start + eighth), radii: band, y: floorY + 0.006)
    }
  }

  private static func paths(_ scene: inout SceneBuilder) {
    /// A walk along points given as (angle, radius) pairs for its two edges.
    func strip(count: Int, y: Float, _ edge: (Int) -> (SIMD3<Float>, SIMD3<Float>)) {
      for i in 0..<count {
        let (a, b) = edge(i)
        let (c, d) = edge(i + 1)
        scene[.path].quad(a, c, d, b, outward: SIMD3(0, 1, 0))
      }
    }
    // Crossing walks sit at different heights so that they do not fight.
    let turn = 2 * Float.pi
    for loop in loops {
      let count = Int(loop.radius * 4)
      strip(count: count, y: floorY + 0.012) { i in
        let angle = Float(i % count) / Float(count) * turn
        return (
          Layout.ring(angle, loop.radius - loop.half, floorY + 0.012),
          Layout.ring(angle, loop.radius + loop.half, floorY + 0.012)
        )
      }
    }
    strip(count: 200, y: floorY + 0.015) { i in
      let angle = Float(i % 200) / 200 * turn
      let radius = windingRadius(angle)
      return (
        Layout.ring(angle, radius - 0.9, floorY + 0.015),
        Layout.ring(angle, radius + 0.9, floorY + 0.015)
      )
    }
    for index in 0..<radials {
      let angle = Float(index) / Float(radials) * turn
      let side = SIMD3(cos(angle), 0, sin(angle)) * radialHalfWidth(index)
      strip(count: 12, y: floorY + 0.018) { i in
        let radius = lerp(loops[0].radius, radialEnd, Float(i) / 12)
        let middle = Layout.ring(angle, radius, floorY + 0.018)
        return (middle - side, middle + side)
      }
    }
  }

  private static func pond(
    _ scene: inout SceneBuilder, plants: Vegetation, generator: inout SeededGenerator
  ) {
    let radius = Layout.pondRadius
    let center = Layout.ring(0, 0, floorY)
    let water = floorY + 0.3
    let segments = 48
    for i in 0..<segments {
      let a = Float(i) / Float(segments) * 2 * .pi
      let b = Float((i + 1) % segments) / Float(segments) * 2 * .pi
      scene[.pond].triangle(
        SIMD3(center.x, water, center.z), Layout.ring(a, radius, water),
        Layout.ring(b, radius, water), outward: SIMD3(0, 1, 0))
      // The stone rim, which keeps everyone out.
      let angle = (a + Float(i + 1) / Float(segments) * 2 * .pi) / 2
      scene.block(
        .shell, center: Layout.ring(angle, radius + 0.25, floorY + 0.22),
        half: SIMD3((radius + 0.55) * tan(.pi / Float(segments)), 0.22, 0.3),
        yaw: Layout.tangentYaw(angle), bevel: 0.08, surface: .stone)
    }
    scene[.lamp].torus(
      center: SIMD3(center.x, water, center.z), radius: radius - 0.15, thickness: 0.035,
      segments: 96, sides: 6)
    // Lily pads, some in flower, away from the middle.
    for i in 0..<46 {
      let angle = generator.float(in: 0...(2 * .pi))
      let distance = generator.float(in: 5...(radius - 0.8))
      let pad = Layout.ring(angle, distance, water + 0.012)
      let size = generator.float(in: 0.2...0.45)
      scene[.leafLight].ellipsoid(
        center: pad, radii: SIMD3(size, 0.012, size), sides: 9, stacks: 3)
      if i % 6 == 0 {
        scene[.blossom].ellipsoid(
          center: pad + SIMD3(0, 0.08, 0), radii: SIMD3(0.12, 0.09, 0.12), sides: 7, stacks: 4)
      }
    }
    // Planting round the plaza, between the walks.
    for i in 0..<64 {
      let angle = (Float(i) + 0.5) / 64 * 2 * .pi
      let p = Layout.ring(angle, 17.9, floorY - 0.1)
      if clearance(angle: angle, radius: 17.9) > 0.3 {
        plants.shrub(&scene, at: p, variant: i, scale: 0.9, flowering: i % 4 == 0)
      }
    }
  }

  /// The landmark in the middle of the pond: two great interlocked rings over a stone island.
  private static func sculpture(_ scene: inout SceneBuilder) {
    let base = Layout.ring(0, 0, floorY)
    scene.pillar(.rock, base: base, radius: 3.2, height: 0.7, surface: .stone, sides: 32)
    scene[.steel].torus(
      center: base + SIMD3(0, 0.72, 0), radius: 3, thickness: 0.14, segments: 48)
    scene[.shell].tube(
      from: base + SIMD3(0, 0.7, 0), to: base + SIMD3(0, 2.2, 0), radius: 0.9, endRadius: 0.35,
      sides: 20)
    let heart = base + SIMD3(0, 6.4, 0)
    scene[.steel].torus(
      center: heart, radius: 4.4, thickness: 0.34, rotation: .yaw(0.5) * .pitch(1.3),
      segments: 72, sides: 12)
    scene[.shell].torus(
      center: heart, radius: 3, thickness: 0.22, rotation: .yaw(-0.9) * .pitch(1.85),
      segments: 56, sides: 12)
    scene[.lamp].ellipsoid(center: heart, radii: SIMD3(repeating: 0.7), sides: 20, stacks: 14)
    scene[.frame].tube(
      from: base + SIMD3(0, 2.2, 0), to: heart, radius: 0.16, endRadius: 0.07, sides: 10)
    scene.light(heart, InkColor(c: 22, m: 0, y: 0, k: 0).linear, radius: 14, intensity: 14)
  }

  /// A round room of glass under a floating disc.
  private static func pavilion(_ scene: inout SceneBuilder) {
    let base = Layout.ring(Layout.pavilionAngle, Layout.pavilionDistance, floorY)
    let radius = Layout.pavilionRadius
    let panes = 16
    let height: Float = 3.5
    func point(_ angle: Float, _ distance: Float, _ y: Float) -> SIMD3<Float> {
      base + SIMD3(sin(angle) * distance, y, -cos(angle) * distance)
    }
    let step = 2 * Float.pi / Float(panes)
    for i in 0..<panes {
      let angle = Float(i) * step
      // Four ways in, each two panes wide.
      if i % 4 > 1 {
        RingBuilding.pane(
          &scene, center: point(angle + step / 2, radius * cos(step / 2), 0),
          halfWidth: radius * sin(step / 2) - 0.08, height: height, yaw: -(angle + step / 2))
      }
      if i % 4 != 1 {
        scene.pillar(
          .shell, base: point(angle, radius, 0), radius: 0.14, height: height + 0.1,
          surface: .stone, sides: 10)
      }
    }
    // The disc roof and its shallow crown.
    scene.pillar(
      .shell, base: base + SIMD3(0, height + 0.1, 0), radius: radius + 2.2, height: 0.32,
      surface: .stone, sides: 48)
    scene[.shell].ellipsoid(
      center: base + SIMD3(0, height + 0.42, 0), radii: SIMD3(radius, 0.7, radius), sides: 40,
      stacks: 10)
    scene[.lamp].torus(
      center: base + SIMD3(0, height + 0.08, 0), radius: radius + 1.5, thickness: 0.05,
      segments: 72, sides: 6)
    scene[.lamp].torus(
      center: base + SIMD3(0, height + 0.06, 0), radius: 2.2, thickness: 0.07, segments: 40,
      sides: 6)
    scene[.floor].tube(
      from: base + SIMD3(0, -0.05, 0), to: base + SIMD3(0, 0.022, 0), radius: radius + 1.2,
      sides: 48)
    // A round bench about the central post.
    scene.pillar(
      .timber, base: base, radius: 1.3, height: 0.48, surface: .stone, sides: 24)
    scene.pillar(
      .shell, base: base, radius: 0.28, height: height + 0.1, surface: .stone, sides: 12)
    scene.light(
      base + SIMD3(0, height - 0.4, 0), InkColor(c: 0, m: 6, y: 22, k: 0).linear, radius: 10,
      intensity: 8)
  }

  /// Fruit trees in curved rows, in every other eighth of the garden.
  private static func orchards(
    _ scene: inout SceneBuilder, plants: Vegetation, generator: inout SeededGenerator
  ) {
    for sector in stride(from: 0, to: radials, by: 2) {
      let start = Float(sector) / Float(radials) * 2 * .pi
      for radius: Float in [39.5, 45, 50.5] {
        let count = Int(radius * .pi / 4 / 5.2)
        for i in 0..<count {
          let angle = start + (Float(i) + 0.5) / Float(count) * .pi / 4
          guard isFree(angle: angle, radius: radius, reach: 1.2) else { continue }
          let base = Layout.ring(angle, radius, floorY)
          let scale = generator.float(in: 0.72...0.84)
          plants.tree(&scene, at: base, yaw: generator.float(in: 0...6.28), scale: scale)
          plants.fruit(&scene, at: base, yaw: generator.float(in: 0...6.28), scale: scale)
        }
      }
    }
  }

  /// Looser clumps of trees and undergrowth everywhere else.
  private static func groves(
    _ scene: inout SceneBuilder, plants: Vegetation, generator: inout SeededGenerator
  ) {
    var trunks: [SIMD2<Float>] = []
    func grove(angle: Float, radius: Float, spread: Float, count: Int, scale: ClosedRange<Float>) {
      for _ in 0..<count {
        let r = radius + generator.float(in: -spread...spread)
        let a = angle + generator.float(in: -spread...spread) / radius
        let size = generator.float(in: scale)
        let base = Layout.ring(a, r, floorY)
        let flat = SIMD2(base.x, base.z)
        guard isFree(angle: a, radius: r, reach: 1.1),
          trunks.allSatisfy({ simd_distance($0, flat) > 2.4 })
        else { continue }
        trunks.append(flat)
        plants.tree(&scene, at: base, yaw: generator.float(in: 0...6.28), scale: size)
        for i in 0..<4 {
          let turn = generator.float(in: 0...6.28)
          let away = generator.float(in: 0.9...2)
          plants.shrub(
            &scene, at: base + SIMD3(cos(turn) * away, -0.1, sin(turn) * away), variant: i,
            scale: generator.float(in: 0.6...1.1), flowering: i == 0)
        }
      }
    }
    for sector in stride(from: 1, to: radials, by: 2) {
      let middle = (Float(sector) + 0.5) / Float(radials) * 2 * .pi
      grove(angle: middle - 0.17, radius: 43, spread: 6, count: 16, scale: 0.9...1.4)
      grove(angle: middle + 0.19, radius: 48, spread: 6, count: 16, scale: 0.9...1.4)
    }
    for i in 0..<16 {
      let angle = (Float(i) + 0.5) / 16 * 2 * .pi
      grove(angle: angle, radius: 60, spread: 2, count: 4, scale: 0.8...1.15)
      grove(
        angle: angle, radius: i % 2 == 0 ? 29.5 : 21, spread: 2.5, count: 3, scale: 0.75...1.05)
    }
  }

  /// Grass tufts, long golden grass and drifts of flowers.
  private static func meadow(
    _ scene: inout SceneBuilder, plants: Vegetation, generator: inout SeededGenerator
  ) {
    for i in 0..<4200 {
      let angle = generator.float(in: 0...(2 * .pi))
      // Spread evenly by area.
      let radius = generator.float(in: 289...3844).squareRoot()
      if clearance(angle: angle, radius: radius) > 0.35, isClearOfPavilion(angle, radius) {
        Outdoors.tuft(
          &scene, at: Layout.ring(angle, radius, floorY), generator: &generator,
          material: i % 3 == 0 ? .meadowBlade : .grassBlade)
      }
    }
    let colours: [Material] = [.blossom, .petalGold, .petalViolet, .petalGold]
    for drift in 0..<70 {
      let angle = generator.float(in: 0...(2 * .pi))
      let radius = generator.float(in: 19...60)
      for _ in 0..<12 {
        let a = angle + generator.float(in: -2.2...2.2) / radius
        let r = radius + generator.float(in: -1.6...1.6)
        if clearance(angle: a, radius: r) > 0.4, isClearOfPavilion(a, r) {
          plants.flowers(
            &scene, at: Layout.ring(a, r, floorY), colour: colours[drift % colours.count],
            yaw: generator.float(in: 0...6.28), scale: generator.float(in: 0.45...0.7))
        }
      }
    }
  }

  private static func isClearOfPavilion(_ angle: Float, _ radius: Float) -> Bool {
    let pavilion = Layout.ring(Layout.pavilionAngle, Layout.pavilionDistance, 0)
    return simd_distance(Layout.ring(angle, radius, 0), pavilion) > Layout.pavilionRadius + 1.5
  }
}
