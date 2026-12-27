import FMCore
import simd

/// The decks of the four wings, what stands on them, and the roof.
enum UpperFloors {
  /// Deck segments along each wing: half a bay each.
  static let segments = (Layout.baysPerQuarter - 3) * 2
  static var segmentAngle: Float { Layout.bayAngle / 2 }
  /// The segments of each wing whose garden rail is left out, to drop down from.
  static let dropSegments = [7, 14]

  /// Balcony doors, by bay offset. The two fronts never share a bay, so no line of sight
  /// crosses the building.
  static let seaDoors: Set<Int> = [-6, -3, 3, 5]
  static let gardenDoors: Set<Int> = [-5, -2, 2, 4]
  static let doorWidth: Float = 2.4
  /// Where the upper floors' columns stand: clear of the line the bridges lead along.
  private static let columnRadius: Float = 73.4
  /// Bays with a ceiling light on the upper floors.
  private static let litBays: Set<Int> = [-4, 4]

  static func wingStart(_ quarter: Float) -> Float { quarter + Layout.atriumHalfAngle }

  /// The angle of the middle of every drop gap.
  static var dropAngles: [Float] {
    Layout.quarters.flatMap { turn in
      dropSegments.map { wingStart(turn) + (Float($0) + 0.5) * segmentAngle }
    }
  }

  static func build(_ scene: inout SceneBuilder, plants: Vegetation) {
    for turn in Layout.quarters {
      for level in 1...3 {
        deck(&scene, turn: turn, level: level)
      }
    }
    for bay in 0..<Layout.bayCount where !Layout.isAtrium(bay) {
      for level in 1...2 {
        interior(&scene, plants: plants, bay: bay, level: level)
      }
      roof(&scene, plants: plants, bay: bay)
    }
  }

  // MARK: Decks

  /// A white deck with rounded noses, its floor finish and its balustrades.
  private static func deck(_ scene: inout SceneBuilder, turn: Float, level: Int) {
    let top = Layout.levelHeight(level)
    let y = top - 0.2
    let isRoof = level == 3
    let edges = Layout.deckRadii(level)
    let (inner, outer) = (edges.lowerBound, edges.upperBound)
    let start = wingStart(turn)
    let wing = start...(start + Float(segments) * segmentAngle)
    RingBuilding.arc(
      &scene[.shell], angles: wing, radii: edges, y: (top - 0.5)...top, segment: segmentAngle)
    for i in 0..<segments {
      let a = start + Float(i) * segmentAngle
      let b = start + Float(i + 1) * segmentAngle
      func strip(_ material: Material, _ from: Float, _ to: Float, lift: Float = 0.012) {
        scene[material].quad(
          Layout.ring(a, from, top + lift), Layout.ring(b, from, top + lift),
          Layout.ring(b, to, top + lift), Layout.ring(a, to, top + lift),
          outward: SIMD3(0, 1, 0))
      }
      scene.slabs.append(
        Slab(
          top: [
            Layout.ring(a, inner, top), Layout.ring(a, outer, top), Layout.ring(b, outer, top),
            Layout.ring(b, inner, top),
          ], thickness: 0.5, surface: .stone))
      if isRoof {
        strip(.paving, inner + 0.3, 68)
        strip(.timber, 68, 73.6)
        strip(.paving, 73.6, outer - 0.3)
        strip(.lamp, 67.9, 68, lift: 0.016)
        strip(.lamp, 73.6, 73.7, lift: 0.016)
      } else {
        let glazing = (Layout.innerRadius + 0.6, Layout.outerRadius - 0.6)
        strip(.timber, inner + 0.3, glazing.0)
        strip(.floor, glazing.0, glazing.1)
        strip(.timber, glazing.1, outer - 0.3)
        strip(.lamp, 66, 66.08, lift: 0.016)
        strip(.lamp, 76, 76.08, lift: 0.016)
      }
      for (nose, sign) in [(outer, Float(1)), (inner, Float(-1))] {
        if sign < 0 && dropSegments.contains(i) {
          // A lit edge marks the way down.
          strip(.lamp, inner + 0.05, inner + 0.25, lift: 0.016)
          continue
        }
        let radius = nose - sign * 0.15
        Circulation.rail(
          &scene, from: Layout.ring(a, radius, top), to: Layout.ring(b, radius, top))
      }
    }
    for (nose, sign) in [(outer, Float(1)), (inner, Float(-1))] {
      // No nose at a drop: it would look like a ledge, and nothing stands on it.
      for i in 0..<segments where !(sign < 0 && dropSegments.contains(i)) {
        let a = start + Float(i) * segmentAngle
        RingBuilding.arc(
          &scene[.shell], angles: a...(a + segmentAngle),
          radii: min(nose, nose + sign * 0.35)...max(nose, nose + sign * 0.35),
          y: (y - 0.17)...(y + 0.07))
      }
      let strip = nose - sign * 0.4
      RingBuilding.arc(
        &scene[.lamp], angles: wing, radii: (strip - 0.1)...(strip + 0.1),
        y: (y - 0.33)...(y - 0.3))
    }
  }

  // MARK: Interiors

  /// One bay of an upper floor: a column, something to take cover behind and a ceiling ring.
  private static func interior(
    _ scene: inout SceneBuilder, plants: Vegetation, bay: Int, level: Int
  ) {
    let top = Layout.levelHeight(level)
    let offset = Layout.bayOffset(bay)
    let angle = Layout.bayStart(bay) + Layout.bayAngle / 2
    let yaw = Layout.tangentYaw(angle)
    let ceiling = Layout.upperStorey - 0.5
    // The column lines at the ends of a wing are left open for the bridge.
    if !Layout.isAtrium(bay - 1) {
      scene.pillar(
        .shell, base: Layout.ring(Layout.bayStart(bay), columnRadius, top), radius: 0.3,
        height: ceiling,
        surface: .stone)
      scene[.timber].tube(
        from: Layout.ring(Layout.bayStart(bay), columnRadius, top),
        to: Layout.ring(Layout.bayStart(bay), columnRadius, top + 0.12), radius: 0.36, sides: 12)
    }
    scene[.lamp].torus(
      center: Layout.ring(angle, 71, top + ceiling - 0.05), radius: 1.2, thickness: 0.05,
      segments: 24, sides: 6)
    if litBays.contains(offset) {
      scene.light(
        Layout.ring(angle, 71, top + 2.7), InkColor(c: 0, m: 6, y: 22, k: 0).linear, radius: 12,
        intensity: 9)
    }
    // Nothing stands where the stairs let out.
    guard abs(offset) > 2 else { return }
    let radius: Float = (bay + level) % 2 == 0 ? 74.5 : 67.5
    let base = Layout.ring(angle, radius, top)
    if level == 1 {
      // A lounge: a long sofa with a high back, and planting.
      scene.block(
        .shell, center: base + SIMD3(0, 0.28, 0), half: SIMD3(1.4, 0.28, 0.55), yaw: yaw,
        bevel: 0.14, surface: .stone)
      let back = simd_quatf.yaw(yaw).act(SIMD3(0, 0, radius > 71 ? -0.38 : 0.38))
      scene.block(
        .timber, center: base + back + SIMD3(0, 0.82, 0), half: SIMD3(1.4, 0.3, 0.13), yaw: yaw,
        bevel: 0.08, surface: .stone)
      if bay % 3 == 0 {
        Outdoors.planter(
          &scene, plants: plants, base: Layout.ring(angle, radius > 71 ? 66.5 : 75.5, top),
          halfWidth: 1.3, yaw: yaw, seed: bay)
      }
    } else {
      // A laboratory: benches with lit screens.
      scene.block(
        .shell, center: base + SIMD3(0, 0.55, 0), half: SIMD3(1.3, 0.55, 0.45), yaw: yaw,
        bevel: 0.12, surface: .metal)
      scene[.frame].box(
        center: base + SIMD3(0, 1.13, 0), half: SIMD3(1.36, 0.035, 0.5), bevel: 0.02,
        rotation: .yaw(yaw))
      scene[.lamp].box(
        center: base + SIMD3(0, 1.45, 0), half: SIMD3(0.5, 0.26, 0.015),
        rotation: .yaw(yaw) * .pitch(-0.15))
    }
  }

  // MARK: Roof

  /// Two rows of solar leaves with a broad walk between them, and a little planting.
  private static func roof(_ scene: inout SceneBuilder, plants: Vegetation, bay: Int) {
    let y = Layout.levelHeight(3)
    let start = Layout.bayStart(bay)
    let offset = Layout.bayOffset(bay)
    for i in 0..<3 {
      // Cross walks through the rows.
      if i == 1 && (abs(offset) == 2 || abs(offset) == 4) { continue }
      let angle = start + (Float(i) + 0.5) / 3 * Layout.bayAngle
      let yaw = Layout.tangentYaw(angle)
      for radius: Float in [65.2, 76.2] {
        scene[.solar].box(
          center: Layout.ring(angle, radius, y + 0.55), half: SIMD3(1.1, 0.04, 1.1),
          rotation: .yaw(yaw) * .pitch(0.22))
        scene[.frame].tube(
          from: Layout.ring(angle, radius, y), to: Layout.ring(angle, radius, y + 0.55),
          radius: 0.07, sides: 6)
        scene.colliders.append(
          Collider(
            shape: .box(
              center: Layout.ring(angle, radius, y + 0.42),
              halfExtents: SIMD3(1.1, 0.42, 1.08), yaw: yaw),
            surface: .metal))
      }
    }
    if abs(offset) == 5 || offset == -7 {
      let angle = start + Layout.bayAngle / 2
      Outdoors.planter(
        &scene, plants: plants, base: Layout.ring(angle, 72.6, y), halfWidth: 1.6,
        yaw: Layout.tangentYaw(angle), seed: bay + 40)
    }
  }
}
