import FMCore
import simd

/// The level's slabs, bucketed by the ground they cover, each with what a query needs to turn
/// it down cheaply.
struct SlabSet: Sendable {
  /// Narrower than this in plan, a slab is a rail or a fin: solid, but never stood on, so
  /// that nothing lands or walks on a handrail. Floors must be at least this wide.
  static let narrowestFloor: Float = 0.3

  /// One slab with its plan and heights worked out once. It answers as `Slab` does.
  struct Prism: Sendable {
    let slab: Slab
    let low: SIMD2<Float>
    let high: SIMD2<Float>
    /// The lowest and highest points of the top face.
    let lowestTop: Float
    let highestTop: Float
    /// Rise of the top per metre along x and z, and its height at `(0, 0)`.
    let gradient: SIMD2<Float>
    let base: Float
    /// The outward unit normals and offsets of the four sides, one side per lane.
    let edgeX: SIMD4<Float>
    let edgeZ: SIMD4<Float>
    let offset: SIMD4<Float>
    /// Whether actors can stand on it: walkable, and no rail.
    let isGround: Bool

    init(_ slab: Slab) {
      self.slab = slab
      low = slab.minimum
      high = slab.maximum
      let normal = slab.normal
      gradient = SIMD2(-normal.x / normal.y, -normal.z / normal.y)
      let first = slab.corners[0]
      base = slab.height(x: first.x, z: first.y) - simd_dot(gradient, first)
      var x = SIMD4<Float>.zero
      var z = SIMD4<Float>.zero
      var offsets = SIMD4<Float>.zero
      var lowest = Float.greatestFiniteMagnitude
      var highest = -Float.greatestFiniteMagnitude
      for i in 0..<4 {
        let corner = slab.corners[i]
        let edge = slab.corners[(i + 1) % 4] - corner
        let out = simd_normalize(SIMD2(-edge.y, edge.x))
        x[i] = out.x
        z[i] = out.y
        offsets[i] = simd_dot(out, corner)
        let top = slab.height(x: corner.x, z: corner.y)
        lowest = min(lowest, top)
        highest = max(highest, top)
      }
      // The width across the narrowest way: for each side, how far the plan reaches from it.
      var width = Float.greatestFiniteMagnitude
      for i in 0..<4 {
        var reach: Float = 0
        for corner in slab.corners {
          reach = max(reach, offsets[i] - x[i] * corner.x - z[i] * corner.y)
        }
        width = min(width, reach)
      }
      isGround = slab.isWalkable && width >= SlabSet.narrowestFloor
      edgeX = x
      edgeZ = z
      offset = offsets
      lowestTop = lowest
      highestTop = highest
    }

    /// How far outside the nearest side `point` is: negative inside.
    func outside(_ point: SIMD2<Float>) -> Float {
      (edgeX * point.x + edgeZ * point.y - offset).max()
    }

    func height(_ point: SIMD2<Float>) -> Float {
      base + gradient.x * point.x + gradient.y * point.y
    }

    /// See `Slab.support`; rails give none.
    func support(_ point: SIMD2<Float>, feet: Float) -> Float? {
      let limit = feet + ActorMetrics.stepHeight
      guard point.x >= low.x - Slab.edgeTolerance, point.x <= high.x + Slab.edgeTolerance,
        point.y >= low.y - Slab.edgeTolerance, point.y <= high.y + Slab.edgeTolerance,
        lowestTop <= limit, isGround, outside(point) <= Slab.edgeTolerance
      else { return nil }
      let top = height(point)
      return top <= limit ? top : nil
    }

    /// Whether the slab could obstruct an actor with its feet at `feet` anywhere within
    /// `margin` of `point`. Cheap, and never wrongly says no.
    func mayObstruct(_ point: SIMD2<Float>, margin: Float, feet: Float, height: Float) -> Bool {
      point.x > low.x - margin && point.x < high.x + margin
        && point.y > low.y - margin && point.y < high.y + margin
        && highestTop > feet + ActorMetrics.stepHeight
        && lowestTop - slab.thickness < feet + height
    }

    /// See `Slab.obstructs`.
    func obstructs(_ point: SIMD2<Float>, radius: Float, feet: Float, height: Float) -> Bool {
      mayObstruct(point, margin: radius, feet: feet, height: height)
        && outside(point) < radius
        && slab.obstructs(x: point.x, z: point.y, radius: radius, feet: feet, height: height)
    }

    /// The shortest push that takes an obstructed circle out of the plan.
    func separation(of point: SIMD2<Float>, radius: Float) -> SIMD2<Float> {
      let distances = edgeX * point.x + edgeZ * point.y - offset
      if distances.max() > Slab.edgeTolerance {
        let away = point - slab.closestPoint(x: point.x, z: point.y)
        let distance = simd_length(away)
        if distance > 1e-6 { return away / distance * max(radius - distance, 0) }
      }
      // The centre is over the slab: leave through the nearest side.
      var side = 0
      for i in 1..<4 where distances[i] > distances[side] { side = i }
      return SIMD2(edgeX[side], edgeZ[side]) * (radius - distances[side])
    }

    /// Where a ray with a unit direction enters the prism.
    func hit(origin: SIMD3<Float>, direction: SIMD3<Float>) -> CollisionWorld.Hit? {
      var entry: Float = 0
      var exit = Float.greatestFiniteMagnitude
      var normal = -direction
      // Narrows the ray to where `value + t * rate` is not positive.
      func clip(_ value: Float, _ rate: Float, _ side: SIMD3<Float>) -> Bool {
        if abs(rate) < 1e-9 { return value <= 0 }
        let t = -value / rate
        if rate < 0 {
          if t > entry {
            entry = t
            normal = side
          }
        } else {
          exit = min(exit, t)
        }
        return entry <= exit
      }
      let flat = SIMD2(origin.x, origin.z)
      // Widened as `contains` is, so that no ray slips between slabs that share an edge.
      let values = edgeX * flat.x + edgeZ * flat.y - offset - Slab.edgeTolerance
      let rates = edgeX * direction.x + edgeZ * direction.z
      for i in 0..<4 {
        guard clip(values[i], rates[i], SIMD3(edgeX[i], 0, edgeZ[i])) else { return nil }
      }
      let above = origin.y - height(flat)
      let climb = direction.y - gradient.x * direction.x - gradient.y * direction.z
      let up = slab.normal
      guard clip(above - Slab.edgeTolerance, climb, up),
        clip(-above - slab.thickness - Slab.edgeTolerance, -climb, -up)
      else { return nil }
      return CollisionWorld.Hit(distance: entry, normal: normal, surface: slab.surface)
    }
  }

  let prisms: [Prism]
  let grid: ColliderGrid

  init(slabs: [Slab], origin: SIMD2<Float>, size: SIMD2<Float>) {
    prisms = slabs.map(Prism.init)
    grid = ColliderGrid(
      bounds: prisms.map { ($0.low, $0.high) }, origin: origin, size: size, cellSize: 2)
  }

  /// The highest of `ground` and the walkable slabs at `point` within a step of `feet`.
  func ground(_ point: SIMD2<Float>, feet: Float, above ground: Float) -> Float {
    var result = ground
    for index in grid.cellContents(at: point) {
      if let top = prisms[Int(index)].support(point, feet: feet), top > result { result = top }
    }
    return result
  }

  /// Whether no slab is in the way of an actor's cylinder.
  func isClear(_ point: SIMD2<Float>, radius: Float, feet: Float, height: Float) -> Bool {
    grid.allSatisfy(along: point, point, margin: radius) {
      !prisms[$0].obstructs(point, radius: radius, feet: feet, height: height)
    }
  }
}
