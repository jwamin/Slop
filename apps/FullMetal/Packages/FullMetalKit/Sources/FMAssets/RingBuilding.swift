import FMCore
import simd

/// The closed ring: glazed ground floor, two upper storeys behind curved white decks, and a
/// full-height glass atrium with a way through at each of the four quarters.
enum RingBuilding {
  private static let floorY = Layout.floorY
  static let segmentAngle: Float = 1.625 * .pi / 180
  /// Height of the atrium vaults above the walls: the roof stairs come up beneath them.
  private static let vaultRise: Float = 4.6

  /// Bays with a way through the glazing, and each opening's width, by the bay's offset from
  /// the middle of its quarter's atrium.
  static let seaDoors: [Int: Float] = [
    -6: 4, -4: 4, -2: 4, -1: 3.6, 0: 6, 1: 3.6, 2: 4, 4: 4, 6: 4,
  ]
  static let gardenDoors: [Int: Float] = [
    -6: 3.6, -4: 3.6, -3: 3.6, -1: 3.6, 0: 5.5, 1: 3.6, 3: 3.6, 4: 3.6, 6: 3.6,
  ]
  /// Wing bays with a ceiling light, by the same offset.
  private static let litBays: Set<Int> = [-5, -3, 3, 5]
  /// Floor pieces round the whole ring.
  private static let floorSegments = Layout.bayCount * 4

  static func build(_ scene: inout SceneBuilder, plants: Vegetation) {
    floor(&scene)
    for bay in 0..<Layout.bayCount {
      let offset = Layout.bayOffset(bay)
      glazing(&scene, bay: bay, radius: Layout.outerRadius, door: seaDoors[offset])
      glazing(&scene, bay: bay, radius: Layout.innerRadius, door: gardenDoors[offset])
      if Layout.isAtrium(bay) {
        atriumBay(&scene, bay: bay)
      } else {
        upperBay(&scene, bay: bay)
        interior(&scene, bay: bay)
      }
    }
    columns(&scene)
    UpperFloors.build(&scene, plants: plants)
    Circulation.build(&scene)
    halo(&scene)
  }

  // MARK: Pieces that follow the curve

  /// Sweeps a rectangle of radius × height along the ring, smooth along the curve, in pieces
  /// no longer than `segment`.
  static func arc(
    _ builder: inout MeshBuilder, angles: ClosedRange<Float>, radii: ClosedRange<Float>,
    y: ClosedRange<Float>, segment: Float = segmentAngle
  ) {
    // The margin keeps a whole number of segments from rounding up to one more.
    let count = max(
      1, Int(((angles.upperBound - angles.lowerBound) / segment - 0.001).rounded(.up)))
    let step = (angles.upperBound - angles.lowerBound) / Float(count)
    for i in 0..<count {
      let a = angles.lowerBound + Float(i) * step
      let b = a + step
      let outA = SIMD3(sin(a), 0, -cos(a))
      let outB = SIMD3(sin(b), 0, -cos(b))
      func p(_ angle: Float, _ radius: Float, _ height: Float) -> SIMD3<Float> {
        Layout.ring(angle, radius, height)
      }
      let (near, far) = (radii.lowerBound, radii.upperBound)
      let (low, high) = (y.lowerBound, y.upperBound)
      builder.quad(
        p(a, far, low), p(b, far, low), p(b, far, high), p(a, far, high),
        outward: outA + outB, normals: [outA, outB, outB, outA])
      builder.quad(
        p(a, near, low), p(b, near, low), p(b, near, high), p(a, near, high),
        outward: -(outA + outB), normals: [-outA, -outB, -outB, -outA])
      builder.quad(
        p(a, near, high), p(b, near, high), p(b, far, high), p(a, far, high),
        outward: SIMD3(0, 1, 0))
      builder.quad(
        p(a, near, low), p(b, near, low), p(b, far, low), p(a, far, low),
        outward: SIMD3(0, -1, 0))
    }
    for (angle, sign) in [(angles.lowerBound, Float(-1)), (angles.upperBound, Float(1))] {
      let tangent = SIMD3(cos(angle), 0, sin(angle)) * sign
      builder.quad(
        Layout.ring(angle, radii.lowerBound, y.lowerBound),
        Layout.ring(angle, radii.upperBound, y.lowerBound),
        Layout.ring(angle, radii.upperBound, y.upperBound),
        Layout.ring(angle, radii.lowerBound, y.upperBound), outward: tangent)
    }
  }

  /// Shot colliders along an arc, one box per segment pair.
  private static func arcColliders(
    _ scene: inout SceneBuilder, angles: ClosedRange<Float>, radii: ClosedRange<Float>,
    y: ClosedRange<Float>, surface: Surface
  ) {
    let span = angles.upperBound - angles.lowerBound
    let count = max(1, Int((span / Layout.bayAngle).rounded(.up)) * 2)
    let step = span / Float(count)
    let radius = (radii.lowerBound + radii.upperBound) / 2
    for i in 0..<count {
      let angle = angles.lowerBound + (Float(i) + 0.5) * step
      scene.colliders.append(
        Collider(
          shape: .box(
            center: Layout.ring(angle, radius, (y.lowerBound + y.upperBound) / 2),
            halfExtents: SIMD3(
              radius * tan(step / 2), (y.upperBound - y.lowerBound) / 2,
              (radii.upperBound - radii.lowerBound) / 2),
            yaw: Layout.tangentYaw(angle)),
          surface: surface))
    }
  }

  // MARK: Parts

  private static func floor(_ scene: inout SceneBuilder) {
    // A single upward face 1.5 cm above the flat terrain, with no collider.
    let y = floorY + 0.015
    let inner = Layout.innerRadius - 0.5
    let outer = Layout.outerRadius + 0.5
    let step = 2 * Float.pi / Float(floorSegments)
    for i in 0..<floorSegments {
      let a = Float(i) * step
      let b = Float((i + 1) % floorSegments) * step
      scene[.floor].quad(
        Layout.ring(a, inner, y), Layout.ring(b, inner, y), Layout.ring(b, outer, y),
        Layout.ring(a, outer, y), outward: SIMD3(0, 1, 0))
    }
    // Inlaid guide lines either side of the concourse.
    for radius in [Layout.innerRadius + 3, Layout.outerRadius - 3] {
      for i in 0..<floorSegments {
        let a = Float(i) * step
        let b = Float((i + 1) % floorSegments) * step
        scene[.lamp].quad(
          Layout.ring(a, radius, y + 0.004), Layout.ring(b, radius, y + 0.004),
          Layout.ring(b, radius + 0.08, y + 0.004), Layout.ring(a, radius + 0.08, y + 0.004),
          outward: SIMD3(0, 1, 0))
      }
    }
  }

  /// A straight run of glazed wall between two ring points, with mullions and a head rail.
  static func pane(
    _ scene: inout SceneBuilder, center: SIMD3<Float>, halfWidth: Float, height: Float,
    yaw: Float
  ) {
    let along = simd_quatf.yaw(yaw).act(SIMD3(1, 0, 0))
    let middle = center + SIMD3(0, height / 2, 0)
    scene.block(
      .glass, center: middle, half: SIMD3(halfWidth, height / 2, 0.04), yaw: yaw,
      surface: .glass)
    let count = max(1, Int((halfWidth * 2 / 1.6).rounded(.up)))
    for i in 0...count {
      let offset = -halfWidth + Float(i) * halfWidth * 2 / Float(count)
      scene[.frame].box(
        center: middle + along * offset, half: SIMD3(0.04, height / 2, 0.09),
        rotation: .yaw(yaw))
    }
    for y in [0.08, height - 0.06] {
      scene[.frame].box(
        center: center + SIMD3(0, y, 0), half: SIMD3(halfWidth, 0.06, 0.07),
        rotation: .yaw(yaw))
    }
  }

  private static func glazing(
    _ scene: inout SceneBuilder, bay: Int, radius: Float, door: Float?
  ) {
    let angle = Layout.bayStart(bay) + Layout.bayAngle / 2
    let yaw = Layout.tangentYaw(angle)
    let half = radius * tan(Layout.bayAngle / 2) - 0.3
    let base = Layout.ring(angle, radius, floorY)
    let along = simd_quatf.yaw(yaw).act(SIMD3(1, 0, 0))
    let height = Layout.groundStorey - 0.3
    guard let door else {
      pane(&scene, center: base, halfWidth: half, height: height, yaw: yaw)
      return
    }
    let side = (half - door / 2) / 2
    for sign: Float in [-1, 1] {
      pane(
        &scene, center: base + along * (sign * (door / 2 + side)), halfWidth: side,
        height: height, yaw: yaw)
      scene.block(
        .steel, center: base + along * (sign * (door / 2 + 0.08)) + SIMD3(0, 1.6, 0),
        half: SIMD3(0.08, 1.6, 0.16), yaw: yaw, bevel: 0.03, surface: .metal)
    }
    // Portal head with a light strip; its underside is 3.2 m up.
    scene.block(
      .shell, center: base + SIMD3(0, 3.4, 0), half: SIMD3(door / 2 + 0.3, 0.2, 0.3), yaw: yaw,
      bevel: 0.08, surface: .stone)
    scene[.lamp].box(
      center: base + SIMD3(0, 3.17, 0), half: SIMD3(door / 2 - 0.1, 0.025, 0.1),
      rotation: .yaw(yaw))
    pane(
      &scene, center: base + SIMD3(0, 3.6, 0), halfWidth: door / 2, height: height - 3.6,
      yaw: yaw)
  }

  private static func columns(_ scene: inout SceneBuilder) {
    for bay in 0..<Layout.bayCount {
      let angle = Layout.bayStart(bay)
      let inAtrium = Layout.isAtrium(bay) || Layout.isAtrium(bay - 1)
      for radius in [Layout.innerRadius, Layout.outerRadius] {
        scene.pillar(
          .shell, base: Layout.ring(angle, radius, floorY), radius: 0.34,
          height: inAtrium ? Layout.roofY - floorY : Layout.groundStorey, surface: .stone)
      }
    }
  }

  private static func upperBay(_ scene: inout SceneBuilder, bay: Int) {
    let offset = Layout.bayOffset(bay)
    let start = Layout.bayStart(bay)
    let angles = start...(start + Layout.bayAngle)
    var y = floorY + Layout.groundStorey
    for _ in 0..<2 {
      let fronts = [
        (Layout.innerRadius + 0.6, UpperFloors.gardenDoors.contains(offset)),
        (Layout.outerRadius - 0.6, UpperFloors.seaDoors.contains(offset)),
      ]
      for (radius, hasDoor) in fronts {
        upperWall(&scene, angles: angles, radius: radius, y: y, hasDoor: hasDoor)
      }
      // Fins shade the sea front; their spacing and tilt give the wall its rhythm.
      for i in 0..<5 {
        let angle = start + (Float(i) + 0.5) / 5 * Layout.bayAngle
        let yaw = Layout.tangentYaw(angle)
        let tilt: Float = i % 2 == 0 ? 0.45 : 0.25
        // The middle of a bay is where its door is.
        if !(i == 2 && UpperFloors.seaDoors.contains(offset)) {
          scene.block(
            .timber, center: Layout.ring(angle, Layout.outerRadius - 0.2, y + 1.85),
            half: SIMD3(0.06, Layout.upperStorey / 2 - 0.2, 0.42), yaw: yaw + tilt, bevel: 0.03,
            surface: .stone)
        }
        if !(i == 2 && UpperFloors.gardenDoors.contains(offset)) {
          scene[.frame].box(
            center: Layout.ring(angle, Layout.innerRadius + 0.5, y + Layout.upperStorey / 2),
            half: SIMD3(0.04, Layout.upperStorey / 2, 0.08), rotation: .yaw(yaw))
        }
      }
      y += Layout.upperStorey
    }
  }

  /// A bay of curved glass wall on an upper floor, perhaps with a doorway onto the balcony.
  private static func upperWall(
    _ scene: inout SceneBuilder, angles: ClosedRange<Float>, radius: Float, y: Float,
    hasDoor: Bool
  ) {
    let radii = (radius - 0.05)...(radius + 0.05)
    func glass(_ angles: ClosedRange<Float>, _ heights: ClosedRange<Float>) {
      arc(&scene[.glass], angles: angles, radii: radii, y: heights)
      arcColliders(&scene, angles: angles, radii: radii, y: heights, surface: .glass)
    }
    let full = y...(y + Layout.upperStorey)
    guard hasDoor else {
      glass(angles, full)
      return
    }
    let middle = (angles.lowerBound + angles.upperBound) / 2
    let half = UpperFloors.doorWidth / 2 / radius
    let head = y + 2.9
    glass(angles.lowerBound...(middle - half), full)
    glass((middle + half)...angles.upperBound, full)
    glass((middle - half)...(middle + half), head...full.upperBound)
    let yaw = Layout.tangentYaw(middle)
    for sign: Float in [-1, 1] {
      scene.block(
        .steel, center: Layout.ring(middle + sign * (half + 0.06 / radius), radius, y + 1.55),
        half: SIMD3(0.06, 1.35, 0.12), yaw: yaw, bevel: 0.02, surface: .metal)
    }
    scene[.lamp].box(
      center: Layout.ring(middle, radius, head - 0.04),
      half: SIMD3(UpperFloors.doorWidth / 2, 0.03, 0.1), rotation: .yaw(yaw))
  }

  /// A full-height glass hall: curtain walls, a vaulted glass roof on white ribs and a bridge.
  private static func atriumBay(_ scene: inout SceneBuilder, bay: Int) {
    let start = Layout.bayStart(bay)
    let angle = start + Layout.bayAngle / 2
    let yaw = Layout.tangentYaw(angle)
    let wallBase = floorY + Layout.groundStorey - 0.3
    for radius in [Layout.innerRadius, Layout.outerRadius] {
      let half = radius * tan(Layout.bayAngle / 2) - 0.3
      var y = wallBase
      while y < Layout.roofY - 0.1 {
        let height = min(Layout.upperStorey, Layout.roofY - y)
        pane(
          &scene, center: Layout.ring(angle, radius, y), halfWidth: half, height: height, yaw: yaw)
        y += height
      }
    }
    vault(&scene, angles: start...(start + Layout.bayAngle))
    for rib in [start, start + Layout.bayAngle] {
      var previous = vaultPoint(rib, 0)
      for i in 1...10 {
        let next = vaultPoint(rib, Float(i) / 10)
        scene[.shell].tube(from: previous, to: next, radius: 0.22, sides: 8)
        previous = next
      }
    }
    // High over the roof bridge, clear of every stair.
    scene[.lamp].torus(
      center: Layout.ring(angle, 71, floorY + 15.7), radius: 1.5, thickness: 0.07,
      rotation: .yaw(yaw) * .pitch(0.25))
    if Layout.bayOffset(bay) == 0 {
      scene.light(
        Layout.ring(angle, 73, floorY + 10.6), InkColor(c: 20, m: 2, y: 0, k: 0).linear, radius: 20,
        intensity: 24)
    }
  }

  private static func vaultPoint(_ angle: Float, _ t: Float) -> SIMD3<Float> {
    let radius = lerp(Layout.innerRadius, Layout.outerRadius, t)
    return Layout.ring(angle, radius, Layout.roofY + vaultRise * sin(t * .pi))
  }

  private static func vault(_ scene: inout SceneBuilder, angles: ClosedRange<Float>) {
    let steps = 10
    let across = 4
    let step = (angles.upperBound - angles.lowerBound) / Float(across)
    for i in 0..<steps {
      for j in 0..<across {
        let a = angles.lowerBound + Float(j) * step
        let b = a + step
        let t = Float(i) / Float(steps)
        let u = Float(i + 1) / Float(steps)
        let p0 = vaultPoint(a, t)
        let p1 = vaultPoint(b, t)
        let p2 = vaultPoint(b, u)
        let p3 = vaultPoint(a, u)
        scene[.glass].quad(p0, p1, p2, p3, outward: SIMD3(0, 1, 0))
        // Seen from inside the hall too, so it has its own underside.
        scene[.glass].quad(p0, p1, p2, p3, outward: SIMD3(0, -1, 0))
        if j == 0 { scene[.steel].tube(from: p0, to: p1 + (p1 - p0) * 3, radius: 0.05, sides: 6) }
      }
      // Shots stop at the glass: one tilted box per strip.
      let angle = (angles.lowerBound + angles.upperBound) / 2
      // As wide as the bay is at the strip's own radius, so that none reaches over the roof
      // beside the vault.
      let radius = lerp(Layout.innerRadius, Layout.outerRadius, (Float(i) + 0.5) / Float(steps))
      let low = vaultPoint(angle, Float(i) / Float(steps))
      let high = vaultPoint(angle, Float(i + 1) / Float(steps))
      // Colliders only yaw, so each strip is a thin flat slab at its mean height.
      scene.colliders.append(
        Collider(
          shape: .box(
            center: (low + high) / 2,
            halfExtents: SIMD3(
              radius * tan((angles.upperBound - angles.lowerBound) / 2),
              max(abs(high.y - low.y) / 2, 0.05),
              (Layout.outerRadius - Layout.innerRadius) / Float(steps) / 2),
            yaw: Layout.tangentYaw(angle)),
          surface: .glass))
    }
  }

  /// Ground floor of a wing: a row of columns, lab benches for cover and ceiling lights.
  private static func interior(_ scene: inout SceneBuilder, bay: Int) {
    let angle = Layout.bayStart(bay) + Layout.bayAngle / 2
    let yaw = Layout.tangentYaw(angle)
    scene.pillar(
      .shell, base: Layout.ring(Layout.bayStart(bay), 71, floorY), radius: 0.3,
      height: Layout.groundStorey, surface: .stone)
    let radius: Float = bay % 2 == 0 ? 74 : 68
    let base = Layout.ring(angle, radius, floorY)
    scene.block(
      .shell, center: base + SIMD3(0, 0.55, 0), half: SIMD3(1.3, 0.55, 0.45), yaw: yaw,
      bevel: 0.12, surface: .metal)
    scene[.frame].box(
      center: base + SIMD3(0, 1.13, 0), half: SIMD3(1.36, 0.035, 0.5), bevel: 0.02,
      rotation: .yaw(yaw))
    scene[.lamp].box(
      center: base + SIMD3(0, 1.45, 0), half: SIMD3(0.5, 0.26, 0.015),
      rotation: .yaw(yaw) * .pitch(-0.15))
    scene[.lamp].torus(
      center: Layout.ring(angle, 71, floorY + Layout.groundStorey - 0.34), radius: 1.2,
      thickness: 0.05, segments: 24, sides: 6)
    if litBays.contains(Layout.bayOffset(bay)) {
      scene.light(
        Layout.ring(angle, 71, floorY + 3.9), InkColor(c: 0, m: 6, y: 22, k: 0).linear, radius: 13,
        intensity: 10)
    }
  }

  /// A thin crown floating over the roof on raked struts.
  private static func halo(_ scene: inout SceneBuilder) {
    let y = Layout.roofY + 5.2
    let angles = 0...(2 * Float.pi)
    arc(&scene[.shell], angles: angles, radii: 70.3...71.7, y: y...(y + 0.3))
    arc(&scene[.lamp], angles: angles, radii: 70.8...71.2, y: (y - 0.04)...y)
    arcColliders(&scene, angles: angles, radii: 70.3...71.7, y: y...(y + 0.3), surface: .metal)
    for bay in 0..<Layout.bayCount where !Layout.isAtrium(bay) && !Layout.isAtrium(bay - 1) {
      let angle = Layout.bayStart(bay)
      for radius: Float in [67, 75] {
        let foot = Layout.ring(angle, radius, Layout.roofY)
        let head = Layout.ring(angle, 71, y)
        scene[.steel].tube(from: foot, to: head, radius: 0.12, endRadius: 0.07)
        // Upright pieces round the lean, as high as anyone on the roof.
        for i in 0..<3 {
          let low = lerp(foot, head, Float(i) * 0.16)
          let high = lerp(foot, head, Float(i + 1) * 0.16)
          scene.colliders.append(
            Collider(
              shape: .cylinder(
                base: SIMD3((low.x + high.x) / 2, low.y, (low.z + high.z) / 2), radius: 0.4,
                height: high.y - low.y),
              surface: .metal))
        }
      }
    }
  }
}
