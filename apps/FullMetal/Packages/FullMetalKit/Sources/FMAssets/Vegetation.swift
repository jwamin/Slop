import FMCore
import simd

/// Plants and rocks built once and placed many times.
struct Vegetation {
  private let palmTrunk: Int
  private let palmCrown: Int
  private let treeTrunk: Int
  private let treeDark: Int
  private let treeLight: Int
  private let shrubs: [Int]
  private let blossoms: Int
  private let rocks: [Rock]

  private struct Rock {
    var mesh: Int
    /// Farthest a vertex reaches from the vertical axis, and highest above the origin.
    var reach: Float
    var top: Float
  }

  private static let palmHeight: Float = 6.4
  private static let palmLean: Float = 0.9

  init(scene: inout SceneBuilder, generator: inout SeededGenerator) {
    palmTrunk = scene.register(Self.makePalmTrunk())
    palmCrown = scene.register(Self.makePalmCrown(&generator))
    var trunk = MeshBuilder()
    trunk.tube(from: .zero, to: SIMD3(0.05, 2.6, 0), radius: 0.26, endRadius: 0.16)
    for i in 0..<5 {
      let angle = Float(i) / 5 * 2 * .pi
      trunk.tube(
        from: SIMD3(0.04, 2.1 + Float(i) * 0.1, 0),
        to: SIMD3(cos(angle) * 1.2, 3.7, sin(angle) * 1.2), radius: 0.11, endRadius: 0.04,
        sides: 6)
    }
    treeTrunk = scene.register(trunk)
    treeDark = scene.register(Self.makeCanopy(&generator, height: 3.8, spread: 1.7, leaves: 420))
    treeLight = scene.register(Self.makeCanopy(&generator, height: 4.5, spread: 1.3, leaves: 260))
    var variants: [Int] = []
    for _ in 0..<2 {
      variants.append(
        scene.register(Self.makeCanopy(&generator, height: 0.4, spread: 0.55, leaves: 130)))
    }
    shrubs = variants
    blossoms = scene.register(Self.makeCanopy(&generator, height: 0.62, spread: 0.5, leaves: 30))
    var stones: [Rock] = []
    for _ in 0..<3 {
      var builder = MeshBuilder()
      builder.boulder(radii: SIMD3(1, 0.7, 0.85), generator: &generator)
      let points = builder.vertices.map(\.position)
      stones.append(
        Rock(
          mesh: scene.register(builder),
          reach: points.map { simd_length(SIMD2($0.x, $0.z)) }.max() ?? 0,
          top: points.map(\.y).max() ?? 0))
    }
    rocks = stones
  }

  private static func spine(_ t: Float) -> SIMD3<Float> {
    SIMD3(palmLean * t * t, palmHeight * t, 0)
  }

  /// The pieces of the palm trunk, shared by its mesh and its colliders.
  private static var palmSegments: [(from: SIMD3<Float>, to: SIMD3<Float>, radius: Float)] {
    let count = 9
    return (0..<count).map { i in
      let t = Float(i) / Float(count)
      return (spine(t), spine(t + 1 / Float(count)), 0.22 - 0.1 * t)
    }
  }

  private static func makePalmTrunk() -> MeshBuilder {
    var builder = MeshBuilder()
    for segment in palmSegments {
      builder.tube(
        from: segment.from, to: segment.to, radius: segment.radius,
        endRadius: segment.radius * 0.78, sides: 9)
    }
    return builder
  }

  private static func makePalmCrown(_ generator: inout SeededGenerator) -> MeshBuilder {
    var builder = MeshBuilder()
    let top = spine(1)
    for i in 0..<10 {
      let angle = Float(i) / 10 * 2 * .pi + generator.float(in: -0.2...0.2)
      let out = SIMD3(cos(angle), 0, sin(angle))
      let side = SIMD3(-sin(angle), 0, cos(angle))
      let length = generator.float(in: 2.4...3.2)
      let rise = generator.float(in: 0.6...1.7)
      func point(_ t: Float) -> SIMD3<Float> {
        top + out * (length * t) + SIMD3(0, rise * t - (rise + 1) * t * t, 0)
      }
      // A midrib with separate leaflets, so the outline reads as a frond.
      for j in 0..<10 {
        let t = Float(j) / 10
        let a = point(t)
        let b = point(t + 0.1)
        builder.quad(
          a - side * 0.03, a + side * 0.03, b + side * 0.02, b - side * 0.02,
          outward: SIMD3(0, 1, 0))
        let width = 0.75 * sin((t * 0.85 + 0.1) * .pi)
        for sign: Float in [-1, 1] {
          let tip = point(t + 0.16) + side * (sign * width) - SIMD3(0, width * 0.35, 0)
          builder.triangle(a, point(t + 0.085), tip, outward: SIMD3(0, 1, 0))
        }
      }
    }
    for i in 0..<4 {
      let angle = Float(i) / 4 * 2 * .pi
      builder.ellipsoid(
        center: top + SIMD3(cos(angle) * 0.17, -0.18, sin(angle) * 0.17),
        radii: SIMD3(repeating: 0.14), sides: 6, stacks: 4)
    }
    return builder
  }

  /// A cloud of leaf cards round `height`.
  private static func makeCanopy(
    _ generator: inout SeededGenerator, height: Float, spread: Float, leaves: Int
  ) -> MeshBuilder {
    var builder = MeshBuilder()
    for _ in 0..<leaves {
      var offset: SIMD3<Float>
      repeat {
        offset = SIMD3(
          generator.float(in: -1...1), generator.float(in: -1...1), generator.float(in: -1...1))
      } while simd_length_squared(offset) > 1 || simd_length_squared(offset) < 0.15
      let center = SIMD3(0, height, 0) + offset * SIMD3(spread, spread * 0.68, spread)
      let turn =
        simd_quatf.yaw(generator.float(in: 0...6.28))
        * .pitch(generator.float(in: -0.9...0.9))
      let size = spread * generator.float(in: 0.13...0.2)
      let along = turn.act(SIMD3(size, 0, 0))
      let across = turn.act(SIMD3(0, 0, size * 0.55))
      builder.quad(
        center - along, center - across, center + along, center + across,
        outward: offset + SIMD3(0, 0.6, 0))
    }
    return builder
  }

  func palm(
    _ scene: inout SceneBuilder, at base: SIMD3<Float>, yaw: Float, scale: Float
  ) {
    scene.place(palmTrunk, .bark, at: base, yaw: yaw, scale: scale)
    scene.place(palmCrown, .frond, at: base, yaw: yaw, scale: scale)
    // One upright cylinder per piece, stepping along the lean.
    for segment in Self.palmSegments {
      var middle = (segment.from + segment.to) / 2
      middle.y = segment.from.y
      scene.colliders.append(
        Collider(
          shape: .cylinder(
            base: base + simd_quatf.yaw(yaw).act(middle) * scale,
            radius: segment.radius * scale, height: (segment.to.y - segment.from.y) * scale),
          surface: .foliage))
    }
  }

  func tree(_ scene: inout SceneBuilder, at base: SIMD3<Float>, yaw: Float, scale: Float) {
    scene.place(treeTrunk, .bark, at: base, yaw: yaw, scale: scale)
    scene.place(treeDark, .leafDark, at: base, yaw: yaw, scale: scale)
    scene.place(treeLight, .leafLight, at: base, yaw: yaw + 1.3, scale: scale)
    scene.colliders.append(
      Collider(
        shape: .cylinder(base: base, radius: 0.27 * scale, height: 2.6 * scale),
        surface: .foliage))
  }

  /// A shrub has no collider: actors and shots pass through it.
  func shrub(
    _ scene: inout SceneBuilder, at base: SIMD3<Float>, variant: Int, scale: Float,
    flowering: Bool = false
  ) {
    scene.place(
      shrubs[variant % shrubs.count], variant % 2 == 0 ? .leafDark : .leafLight, at: base,
      yaw: Float(variant), scale: scale)
    if flowering {
      scene.place(blossoms, .blossom, at: base, yaw: Float(variant) * 2.1, scale: scale)
    }
  }

  /// A clump of meadow flowers, low enough to walk through.
  func flowers(
    _ scene: inout SceneBuilder, at base: SIMD3<Float>, colour: Material, yaw: Float,
    scale: Float
  ) {
    // The blossom mesh floats 0.62 up; lower it to just above the grass.
    scene.place(blossoms, colour, at: base - SIMD3(0, 0.3 * scale, 0), yaw: yaw, scale: scale)
  }

  /// Fruit among the leaves of a tree standing at `base`.
  func fruit(_ scene: inout SceneBuilder, at base: SIMD3<Float>, yaw: Float, scale: Float) {
    scene.place(
      blossoms, .petalGold, at: base + SIMD3(0, 1.7 * scale, 0), yaw: yaw, scale: 3 * scale)
  }

  /// A boulder half sunk into the ground.
  func rock(
    _ scene: inout SceneBuilder, at base: SIMD3<Float>, variant: Int, yaw: Float, size: Float
  ) {
    let rock = rocks[variant % rocks.count]
    let sink = size * 0.15
    scene.place(rock.mesh, .rock, at: base + SIMD3(0, sink, 0), yaw: yaw, scale: size)
    // Enclose the drawn stone, so the camera can never get inside it.
    scene.colliders.append(
      Collider(
        shape: .cylinder(base: base, radius: rock.reach * size, height: rock.top * size + sink),
        surface: .stone))
  }
}
