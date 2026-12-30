import FMCore
import simd

/// Stairs, bridges and landings in the four atria, and the rails that edge every floor.
///
/// Each atrium is planned in its own frame: `u` runs along the ring, towards increasing angle,
/// and `v` outwards along the atrium's middle radius. The wings before and after an atrium
/// are on its `-u` and `+u` sides.
enum Circulation {
  /// One straight flight of stairs, from `bottom` up to `top`.
  struct Flight {
    /// The floors joined: 0 is the ground.
    var from: Int
    /// Where the flight starts and ends, along `u`.
    var bottom: Float
    var top: Float
    /// Its two sides, along `v`.
    var v: ClosedRange<Float>
  }

  /// Ground to second floor, second to third, third to roof. The first lands on the wing
  /// before the atrium, the next on the wing after it, the last on the wing before again, out
  /// on the roof under the vault.
  static let flights = [
    Flight(from: 0, bottom: -0.7, top: -10.5, v: 65.2...67.8),
    Flight(from: 1, bottom: -4.5, top: 4.5, v: 74.2...76.8),
    Flight(from: 2, bottom: 4.5, top: -4.5, v: 66.3...68.4),
  ]
  /// The bridge across each atrium on every upper floor, as radii.
  static let bridge: ClosedRange<Float> = 69.5...72.5

  private static let slabThickness: Float = 0.3
  private static let railHeight: Float = 1.15
  private static let treadRun: Float = 0.35

  /// A point of the atrium at `turn`.
  static func point(_ turn: Float, _ u: Float, _ v: Float, _ y: Float) -> SIMD3<Float> {
    Layout.ring(turn, v, y) + SIMD3(cos(turn), 0, sin(turn)) * u
  }

  /// How far along `u` the ends of the wings are, at `v`.
  static func wingEnd(_ v: Float) -> Float { v * tan(Layout.atriumHalfAngle) }

  static func build(_ scene: inout SceneBuilder) {
    for turn in Layout.quarters {
      for flight in flights {
        stair(&scene, turn: turn, flight: flight)
      }
      for level in 1...3 {
        bridge(&scene, turn: turn, level: level)
        wingEndRails(&scene, turn: turn, level: level)
      }
    }
  }

  // MARK: Stairs

  private static func stair(_ scene: inout SceneBuilder, turn: Float, flight: Flight) {
    let low = Layout.levelHeight(flight.from)
    let high = Layout.levelHeight(flight.from + 1)
    let (near, far) = (flight.v.lowerBound, flight.v.upperBound)
    func quad(_ v0: Float, _ v1: Float, _ lift: Float) -> [SIMD3<Float>] {
      [
        point(turn, flight.bottom, v0, low + lift), point(turn, flight.bottom, v1, low + lift),
        point(turn, flight.top, v1, high + lift), point(turn, flight.top, v0, high + lift),
      ]
    }
    // What is walked on is one smooth slope; the treads are only drawn.
    scene.slabs.append(Slab(top: quad(near, far, 0), thickness: slabThickness, surface: .stone))
    scene[.shell].prism(top: quad(near, far, -0.1), thickness: slabThickness - 0.1)
    let run = abs(flight.top - flight.bottom)
    let count = Int((run / treadRun).rounded(.up))
    let along: Float = flight.top > flight.bottom ? 1 : -1
    for i in 0..<count {
      let t = (Float(i) + 0.5) / Float(count)
      let u = flight.bottom + along * run * t
      let y = lerp(low, high, t)
      scene[.floor].box(
        center: point(turn, u, (near + far) / 2, y - 0.07),
        half: SIMD3(run / Float(count) / 2 - 0.012, 0.07, (far - near) / 2 - 0.1),
        rotation: .yaw(Layout.tangentYaw(turn)))
      // A lit nosing on each step, at its lower edge.
      scene[.lamp].box(
        center: point(turn, u - along * (run / Float(count) / 2 - 0.02), (near + far) / 2, y),
        half: SIMD3(0.012, 0.006, (far - near) / 2 - 0.25),
        rotation: .yaw(Layout.tangentYaw(turn)))
    }
    for v in [near + 0.05, far - 0.05] {
      // A sloped rail: a thin slab from the stair's surface to the handrail.
      scene.slabs.append(
        Slab(
          top: quad(v - 0.05, v + 0.05, railHeight), thickness: railHeight, surface: .glass))
      scene[.steel].prism(top: quad(v - 0.05, v + 0.05, railHeight), thickness: 0.08)
      scene[.glass].prism(top: quad(v - 0.015, v + 0.015, railHeight - 0.08), thickness: 0.95)
      scene[.shell].prism(top: quad(v - 0.06, v + 0.06, 0.1), thickness: slabThickness + 0.1)
    }
    // Flat landings run from each end of the flight to the wing it serves.
    if flight.from > 0 {
      landing(&scene, turn: turn, v: flight.v, from: flight.bottom, side: -along, y: low)
    }
    landing(&scene, turn: turn, v: flight.v, from: flight.top, side: along, y: high)
  }

  private static func landing(
    _ scene: inout SceneBuilder, turn: Float, v: ClosedRange<Float>, from u: Float, side: Float,
    y: Float
  ) {
    let (near, far) = (v.lowerBound, v.upperBound)
    let top = [
      point(turn, u, near, y), point(turn, u, far, y),
      point(turn, side * wingEnd(far), far, y), point(turn, side * wingEnd(near), near, y),
    ]
    scene.slabs.append(Slab(top: top, thickness: slabThickness, surface: .stone))
    scene[.shell].prism(top: top, thickness: slabThickness)
    finish(&scene, top, y: y)
    for edge in [near + 0.05, far - 0.05] {
      rail(
        &scene, from: point(turn, u, edge, y),
        to: point(turn, side * wingEnd(edge), edge, y))
    }
  }

  /// The floor laid over a level slab: timber on the roof walk, as on the decks.
  private static func finish(_ scene: inout SceneBuilder, _ top: [SIMD3<Float>], y: Float) {
    let lifted = top.map { $0 + SIMD3(0, 0.012, 0) }
    scene[y == Layout.levelHeight(3) ? .timber : .floor].quad(
      lifted[0], lifted[1], lifted[2], lifted[3], outward: SIMD3(0, 1, 0))
  }

  /// A level glass balustrade with a steel cap, standing on a floor, and its collider.
  static func rail(_ scene: inout SceneBuilder, from: SIMD3<Float>, to: SIMD3<Float>) {
    let along = to - from
    let length = simd_length(along)
    guard length > 0.05 else { return }
    let yaw = atan2(-along.z, along.x)
    let middle = (from + to) / 2
    scene[.glass].box(
      center: middle + SIMD3(0, railHeight / 2, 0),
      half: SIMD3(length / 2, railHeight / 2, 0.02), rotation: .yaw(yaw))
    scene[.steel].box(
      center: middle + SIMD3(0, railHeight + 0.04, 0), half: SIMD3(length / 2, 0.04, 0.05),
      rotation: .yaw(yaw))
    let height = railHeight + 0.08
    scene.colliders.append(
      Collider(
        shape: .box(
          center: middle + SIMD3(0, height / 2, 0),
          halfExtents: SIMD3(length / 2, height / 2, 0.05),
          yaw: yaw),
        surface: .glass))
  }

  // MARK: Bridges and ends

  private static func bridge(_ scene: inout SceneBuilder, turn: Float, level: Int) {
    let y = Layout.levelHeight(level)
    let start = turn - Layout.atriumHalfAngle
    let step = Layout.bayAngle / 2
    for i in 0..<6 {
      let a = start + Float(i) * step
      let b = start + Float(i + 1) * step
      let corners = [
        Layout.ring(a, bridge.lowerBound, y), Layout.ring(a, bridge.upperBound, y),
        Layout.ring(b, bridge.upperBound, y), Layout.ring(b, bridge.lowerBound, y),
      ]
      scene.slabs.append(Slab(top: corners, thickness: slabThickness, surface: .stone))
      scene[.shell].prism(top: corners, thickness: slabThickness)
      finish(&scene, corners, y: y)
      for radius in [bridge.lowerBound + 0.05, bridge.upperBound - 0.05] {
        rail(&scene, from: Layout.ring(a, radius, y), to: Layout.ring(b, radius, y))
      }
      let middle = (bridge.lowerBound + bridge.upperBound) / 2
      scene[.lamp].quad(
        Layout.ring(a, middle - 0.05, y - slabThickness - 0.005),
        Layout.ring(a, middle + 0.05, y - slabThickness - 0.005),
        Layout.ring(b, middle + 0.05, y - slabThickness - 0.005),
        Layout.ring(b, middle - 0.05, y - slabThickness - 0.005), outward: SIMD3(0, -1, 0))
    }
  }

  /// The radii at which something joins the end of a wing: `side` -1 is the wing before the
  /// atrium, 1 the one after.
  static func openings(level: Int, side: Float) -> [ClosedRange<Float>] {
    let stretch = 1 / cos(Layout.atriumHalfAngle)
    var result = [bridge]
    for flight in flights {
      let along: Float = flight.top > flight.bottom ? 1 : -1
      let arrives = flight.from + 1 == level && along == side
      let leaves = flight.from == level && -along == side
      if arrives || leaves {
        result.append((flight.v.lowerBound * stretch)...(flight.v.upperBound * stretch))
      }
    }
    return result.sorted { $0.lowerBound < $1.lowerBound }
  }

  private static func wingEndRails(_ scene: inout SceneBuilder, turn: Float, level: Int) {
    let y = Layout.levelHeight(level)
    let edges = Layout.deckRadii(level)
    for side: Float in [-1, 1] {
      let angle = turn + side * Layout.atriumHalfAngle
      var start = edges.lowerBound + 0.15
      var gaps = openings(level: level, side: side)
      gaps.append((edges.upperBound - 0.15)...(edges.upperBound - 0.15))
      for gap in gaps {
        if gap.lowerBound > start {
          // Just inside the wing, so that the rail stands on its deck.
          let inset = angle + side * 0.06 / start
          rail(
            &scene, from: Layout.ring(inset, start, y), to: Layout.ring(inset, gap.lowerBound, y))
        }
        start = gap.upperBound
      }
    }
  }
}
