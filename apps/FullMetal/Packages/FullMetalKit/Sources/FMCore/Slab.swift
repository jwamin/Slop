import simd

/// A solid, static convex prism with four vertical sides and a planar top that may slope:
/// floors, decks, bridges and the smooth ramps under stairs.
///
/// Actors stand on it, its sides and underside block them, and it stops shots and sight.
/// `Conventions` states the movement rules. The underside is parallel to the top,
/// `thickness` below it.
///
/// A slab is convenient where a `Collider` is not: it can be walked on, sloped and shaped
/// as a wedge of a ring.
public struct Slab: Sendable, Equatable {
  /// How far outside an edge, in plan, a point still counts as inside. Slabs that share an
  /// edge therefore both contain the points on it, with no crack between them.
  public static let edgeTolerance: Float = 0.001
  /// How far the fourth corner may lie from the plane of the other three.
  public static let planarTolerance: Float = 0.005
  /// The least width in plan, across its narrowest way, of a slab that can be stood on. A
  /// narrower one is a rail or a fin: solid, but not ground.
  public static let narrowestFloor: Float = 0.3

  /// The corners in plan, as `(x, z)`, counter-clockwise seen from above.
  public let corners: [SIMD2<Float>]
  /// Vertical distance from the top to the underside.
  public let thickness: Float
  public var surface: Surface
  /// Whether actors can stand on the top: it is no steeper than
  /// `ActorMetrics.maximumWalkableSlope` and the slab is at least `narrowestFloor` wide. Only
  /// such a slab is ground.
  public let isWalkable: Bool

  /// Rise of the top per metre along x and z.
  private let gradient: SIMD2<Float>
  /// Height of the top at `corners[0]`.
  private let originHeight: Float

  /// Creates a slab from the corners of its top face.
  ///
  /// - Parameters:
  ///   - top: Four world positions going round the face, in either direction. They must form
  ///     a strictly convex quadrilateral in plan and lie in one plane. A sloped face whose
  ///     two level edges are not parallel is not planar.
  ///   - thickness: Vertical depth of the prism, above zero.
  ///   - surface: What it is made of.
  public init(top: [SIMD3<Float>], thickness: Float, surface: Surface) {
    precondition(top.count == 4, "a slab has four corners")
    precondition(thickness > 0, "a slab has some thickness")
    var points = top
    var area: Float = 0
    for i in 0..<4 {
      let a = top[i]
      let b = top[(i + 1) % 4]
      area += a.x * b.z - b.x * a.z
    }
    // In (x, z), counter-clockwise seen from above has a negative signed area.
    if area > 0 { points.reverse() }
    let plan = points.map { SIMD2($0.x, $0.z) }
    for i in 0..<4 {
      let first = plan[(i + 1) % 4] - plan[i]
      let second = plan[(i + 2) % 4] - plan[(i + 1) % 4]
      precondition(Self.cross(first, second) < 0, "a slab is convex")
    }

    let first = plan[1] - plan[0]
    let second = plan[2] - plan[0]
    let rise = SIMD2(points[1].y - points[0].y, points[2].y - points[0].y)
    let determinant = Self.cross(first, second)
    let gradient = SIMD2(
      (rise.x * second.y - rise.y * first.y) / determinant,
      (first.x * rise.y - second.x * rise.x) / determinant)
    let fourth = points[0].y + simd_dot(gradient, plan[3] - plan[0])
    precondition(abs(fourth - points[3].y) <= Self.planarTolerance, "a slab's top is planar")

    corners = plan
    self.thickness = thickness
    self.surface = surface
    self.gradient = gradient
    originHeight = points[0].y
    let normalY = 1 / (1 + simd_length_squared(gradient)).squareRoot()
    isWalkable =
      normalY >= cos(ActorMetrics.maximumWalkableSlope)
      // A millimetre of grace, for a floor built exactly that wide far from the origin.
      && Self.width(of: plan) >= Self.narrowestFloor - Self.edgeTolerance
  }

  /// Creates a slab with a level top at height `top`, from its corners in plan as `(x, z)`.
  public init(corners: [SIMD2<Float>], top: Float, thickness: Float, surface: Surface) {
    self.init(
      top: corners.map { SIMD3($0.x, top, $0.y) }, thickness: thickness, surface: surface)
  }

  // MARK: - Shape

  /// The minimum `(x, z)` of the corners.
  public var minimum: SIMD2<Float> {
    corners.dropFirst().reduce(corners[0]) { simd_min($0, $1) }
  }

  /// The maximum `(x, z)` of the corners.
  public var maximum: SIMD2<Float> {
    corners.dropFirst().reduce(corners[0]) { simd_max($0, $1) }
  }

  /// Unit upward normal of the top face.
  public var normal: SIMD3<Float> {
    simd_normalize(SIMD3(-gradient.x, 1, -gradient.y))
  }

  /// Whether `(x, z)` lies over the slab, edges included (see `edgeTolerance`).
  public func contains(x: Float, z: Float) -> Bool {
    let point = SIMD2(x, z)
    for i in 0..<4 {
      let edge = corners[(i + 1) % 4] - corners[i]
      // Positive is outside.
      if Self.cross(edge, point - corners[i]) > Self.edgeTolerance * simd_length(edge) {
        return false
      }
    }
    return true
  }

  /// Height of the top's plane at `(x, z)`, also outside the slab.
  public func height(x: Float, z: Float) -> Float {
    originHeight + simd_dot(gradient, SIMD2(x, z) - corners[0])
  }

  /// The point of the slab's plan nearest to `(x, z)`: the point itself when inside.
  public func closestPoint(x: Float, z: Float) -> SIMD2<Float> {
    let point = SIMD2(x, z)
    if contains(x: x, z: z) { return point }
    var best = corners[0]
    var bestDistance = Float.greatestFiniteMagnitude
    for i in 0..<4 {
      let start = corners[i]
      let along = corners[(i + 1) % 4] - start
      let t = min(max(simd_dot(point - start, along) / simd_length_squared(along), 0), 1)
      let candidate = start + along * t
      let distance = simd_distance_squared(point, candidate)
      if distance < bestDistance {
        best = candidate
        bestDistance = distance
      }
    }
    return best
  }

  // MARK: - Actors

  /// The height an actor with its feet at `feet` would stand at on this slab at `(x, z)`,
  /// or `nil` if the slab is not ground for it: not walkable (see `isWalkable`), not under
  /// the point, or more than `ActorMetrics.stepHeight` above the feet.
  public func support(x: Float, z: Float, feet: Float) -> Float? {
    guard isWalkable, contains(x: x, z: z) else { return nil }
    let top = height(x: x, z: z)
    return top <= feet + ActorMetrics.stepHeight ? top : nil
  }

  /// Whether the slab is in the way of an actor's cylinder centred on `(x, z)` with its feet
  /// at `feet`, as a wall or as something for its head to hit.
  ///
  /// Judged at the point of the slab nearest the centre: it must be within `radius`, with the
  /// top there more than a step above the feet and the underside below the head.
  public func obstructs(x: Float, z: Float, radius: Float, feet: Float, height: Float) -> Bool {
    let nearest = closestPoint(x: x, z: z)
    let distance = simd_distance(nearest, SIMD2(x, z))
    // Touching is not overlapping.
    guard distance == 0 || distance < radius - 1e-4 else { return false }
    let top = self.height(x: nearest.x, z: nearest.y)
    return top > feet + ActorMetrics.stepHeight && top - thickness < feet + height
  }

  /// The least distance between two parallel lines that hold the plan between them, one of
  /// them along a side.
  private static func width(of plan: [SIMD2<Float>]) -> Float {
    var width = Float.greatestFiniteMagnitude
    for i in 0..<4 {
      let edge = plan[(i + 1) % 4] - plan[i]
      var reach: Float = 0
      for corner in plan {
        reach = max(reach, abs(cross(edge, corner - plan[i])))
      }
      width = min(width, reach / simd_length(edge))
    }
    return width
  }

  private static func cross(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Float {
    a.x * b.y - a.y * b.x
  }
}
