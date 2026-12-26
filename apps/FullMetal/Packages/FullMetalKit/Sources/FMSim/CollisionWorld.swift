import FMCore
import simd

/// Movement and ray queries against the static level.
struct CollisionWorld: Sendable {
  struct Hit {
    var distance: Float
    var normal: SIMD3<Float>
    var surface: Surface
  }

  let level: LevelData
  let grid: ColliderGrid

  init(level: LevelData) {
    self.level = level
    grid = ColliderGrid(
      colliders: level.colliders, origin: level.terrain.origin,
      size: level.terrain.maximum - level.terrain.origin)
  }

  private var terrain: Heightfield { level.terrain }

  // MARK: - Movement

  /// Moves an actor standing at `position` by the horizontal `delta`, sliding along walls,
  /// steep ground, deep water and the level's edges. Returns the new feet position.
  func move(
    from position: SIMD3<Float>, by delta: SIMD2<Float>, radius: Float, height: Float
  ) -> SIMD3<Float> {
    let length = simd_length(delta)
    guard length > 0 else { return position }
    let longestStep = min(radius * 0.5, terrain.cellSize * 0.5)
    let steps = max(Int((length / longestStep).rounded(.up)), 1)
    let step = delta / Float(steps)
    var current = SIMD2(position.x, position.z)
    for _ in 0..<steps {
      current = advance(current, by: step, radius: radius, height: height)
    }
    return SIMD3(current.x, terrain.height(x: current.x, z: current.y), current.y)
  }

  private func advance(
    _ start: SIMD2<Float>, by step: SIMD2<Float>, radius: Float, height: Float
  ) -> SIMD2<Float> {
    // The whole step first, then the part along the ground's contour, then single axes.
    var candidates = [step]
    let normal = terrain.normal(x: start.x + step.x, z: start.y + step.y)
    let downhill = SIMD2(normal.x, normal.z)
    if simd_length_squared(downhill) > 1e-8 {
      let axis = simd_normalize(downhill)
      candidates.append(step - axis * simd_dot(step, axis))
    }
    candidates.append(SIMD2(step.x, 0))
    candidates.append(SIMD2(0, step.y))

    for candidate in candidates where candidate != .zero {
      let target = resolve(clampToBounds(start + candidate, radius: radius), radius, height)
      guard let target, isPassable(from: start, to: target) else { continue }
      return target
    }
    return start
  }

  private func clampToBounds(_ point: SIMD2<Float>, radius: Float) -> SIMD2<Float> {
    simd_clamp(point, terrain.origin + radius, terrain.maximum - radius)
  }

  /// Whether the ground allows going from `start` to `end`: not uphill onto a steep slope and
  /// not further into water that is too deep.
  private func isPassable(from start: SIMD2<Float>, to end: SIMD2<Float>) -> Bool {
    let from = terrain.height(x: start.x, z: start.y)
    let to = terrain.height(x: end.x, z: end.y)
    if to > from, isSteep(end) { return false }
    if to < from, isTooDeep(height: to) { return false }
    return true
  }

  func isSteep(_ point: SIMD2<Float>) -> Bool {
    terrain.normal(x: point.x, z: point.y).y < cos(ActorMetrics.maximumWalkableSlope)
  }

  func isTooDeep(height: Float) -> Bool {
    level.waterLevel - height > level.maximumWadeDepth
  }

  /// Pushes a circle out of all colliders it overlaps. Returns `nil` if it cannot be freed.
  private func resolve(_ point: SIMD2<Float>, _ radius: Float, _ height: Float) -> SIMD2<Float>? {
    var result = point
    for _ in 0..<4 {
      var moved = false
      // A margin beyond the radius covers what a push can bring within reach.
      for index in grid.indices(near: result, margin: radius + 1) {
        let collider = level.colliders[Int(index)]
        let feet = terrain.height(x: result.x, z: result.y)
        guard Self.blocks(collider, feet: feet, height: height),
          let push = Self.separation(of: result, radius: radius, from: collider)
        else { continue }
        result += push
        moved = true
      }
      if !moved { return clampedInside(result, radius) }
    }
    return nil
  }

  private func clampedInside(_ point: SIMD2<Float>, _ radius: Float) -> SIMD2<Float>? {
    simd_distance(point, clampToBounds(point, radius: radius)) < 1e-4 ? point : nil
  }

  /// Whether a collider is in the height range of an actor with its feet at `feet`.
  static func blocks(_ collider: Collider, feet: Float, height: Float) -> Bool {
    let range: (low: Float, high: Float)
    switch collider.shape {
    case .box(let center, let halfExtents, _):
      range = (center.y - halfExtents.y, center.y + halfExtents.y)
    case .cylinder(let base, _, let tall):
      range = (base.y, base.y + tall)
    }
    return range.high > feet + 0.05 && range.low < feet + height
  }

  /// The push that takes a circle out of the collider's footprint, or `nil` if it is outside.
  static func separation(
    of point: SIMD2<Float>, radius: Float, from collider: Collider
  ) -> SIMD2<Float>? {
    let tolerance: Float = 1e-4
    switch collider.shape {
    case .cylinder(let base, let otherRadius, _):
      let offset = point - SIMD2(base.x, base.z)
      let distance = simd_length(offset)
      let reach = radius + otherRadius
      guard distance < reach - tolerance else { return nil }
      let direction = distance > 1e-6 ? offset / distance : SIMD2(1, 0)
      return direction * (reach - distance)
    case .box(let center, let halfExtents, let yaw):
      let local = rotate(point - SIMD2(center.x, center.z), by: -yaw)
      let half = SIMD2(halfExtents.x, halfExtents.z)
      let offset = local - simd_clamp(local, -half, half)
      let distance = simd_length(offset)
      if distance > 1e-6 {
        guard distance < radius - tolerance else { return nil }
        return rotate(offset / distance * (radius - distance), by: yaw)
      }
      // The centre is inside the box: leave through the nearest face.
      let depth = half - simd_abs(local)
      var push = SIMD2<Float>.zero
      if depth.x < depth.y {
        push.x = (local.x < 0 ? -1 : 1) * (depth.x + radius)
      } else {
        push.y = (local.y < 0 ? -1 : 1) * (depth.y + radius)
      }
      return rotate(push, by: yaw)
    }
  }

  /// Rotates an `(x, z)` vector by `yaw` about +y.
  private static func rotate(_ v: SIMD2<Float>, by yaw: Float) -> SIMD2<Float> {
    let c = cos(yaw)
    let s = sin(yaw)
    return SIMD2(c * v.x + s * v.y, -s * v.x + c * v.y)
  }

  // MARK: - Rays

  /// The nearest collider or terrain hit along a ray with a unit direction.
  func raycast(origin: SIMD3<Float>, direction: SIMD3<Float>, range: Float) -> Hit? {
    var nearest = terrainHit(origin: origin, direction: direction, range: range)
    let start = SIMD2(origin.x, origin.z)
    let end = start + SIMD2(direction.x, direction.z) * (nearest?.distance ?? range)
    var closest: (hit: Hit, index: Int)?
    _ = grid.allSatisfy(along: start, end, margin: 0.01) { index in
      let limit = closest?.hit.distance ?? nearest?.distance ?? range
      if let hit = Self.hit(level.colliders[index], origin: origin, direction: direction),
        // Of equally near colliders the later one wins, whatever order the cells come in.
        hit.distance < limit || (hit.distance == limit && index >= (closest?.index ?? 0))
      {
        closest = (hit, index)
      }
      return true
    }
    if let closest { nearest = closest.hit }
    return nearest
  }

  /// Whether no collider or terrain lies between two points.
  func isVisible(_ target: SIMD3<Float>, from origin: SIMD3<Float>) -> Bool {
    let offset = target - origin
    let distance = simd_length(offset)
    guard distance > 1e-4 else { return true }
    return raycast(origin: origin, direction: offset / distance, range: distance) == nil
  }

  static func hit(_ collider: Collider, origin: SIMD3<Float>, direction: SIMD3<Float>) -> Hit? {
    switch collider.shape {
    case .box(let center, let halfExtents, let yaw):
      let offset = origin - center
      let flatOrigin = rotate(SIMD2(offset.x, offset.z), by: -yaw)
      let flatDirection = rotate(SIMD2(direction.x, direction.z), by: -yaw)
      let o = SIMD3(flatOrigin.x, offset.y, flatOrigin.y)
      let d = SIMD3(flatDirection.x, direction.y, flatDirection.y)
      var entry: Float = 0
      var exit = Float.greatestFiniteMagnitude
      var normal = SIMD3<Float>.zero
      for axis in 0..<3 {
        if abs(d[axis]) < 1e-9 {
          if abs(o[axis]) > halfExtents[axis] { return nil }
          continue
        }
        let a = (-halfExtents[axis] - o[axis]) / d[axis]
        let b = (halfExtents[axis] - o[axis]) / d[axis]
        if min(a, b) > entry {
          entry = min(a, b)
          normal = .zero
          normal[axis] = d[axis] > 0 ? -1 : 1
        }
        exit = min(exit, max(a, b))
        if entry > exit { return nil }
      }
      if normal == .zero { return Hit(distance: 0, normal: -direction, surface: collider.surface) }
      let flatNormal = rotate(SIMD2(normal.x, normal.z), by: yaw)
      return Hit(
        distance: entry, normal: SIMD3(flatNormal.x, normal.y, flatNormal.y),
        surface: collider.surface)
    case .cylinder(let base, let radius, let height):
      return cylinderHit(
        base: base, radius: radius, height: height, origin: origin, direction: direction
      ).map { Hit(distance: $0.distance, normal: $0.normal, surface: collider.surface) }
    }
  }

  /// Ray against a capped vertical cylinder.
  static func cylinderHit(
    base: SIMD3<Float>, radius: Float, height: Float,
    origin: SIMD3<Float>, direction: SIMD3<Float>
  ) -> (distance: Float, normal: SIMD3<Float>)? {
    let o = origin - base
    var entry: Float = 0
    var exit = Float.greatestFiniteMagnitude
    var normal = -direction

    let a = direction.x * direction.x + direction.z * direction.z
    let b = o.x * direction.x + o.z * direction.z
    let c = o.x * o.x + o.z * o.z - radius * radius
    if a < 1e-9 {
      if c > 0 { return nil }
    } else {
      let discriminant = b * b - a * c
      if discriminant < 0 { return nil }
      let root = discriminant.squareRoot()
      let near = (-b - root) / a
      if near > entry {
        entry = near
        let point = o + direction * near
        normal = SIMD3(point.x, 0, point.z) / radius
      }
      exit = (-b + root) / a
    }

    if abs(direction.y) < 1e-9 {
      if o.y < 0 || o.y > height { return nil }
    } else {
      let bottom = -o.y / direction.y
      let top = (height - o.y) / direction.y
      if min(bottom, top) > entry {
        entry = min(bottom, top)
        normal = SIMD3(0, direction.y > 0 ? -1 : 1, 0)
      }
      exit = min(exit, max(bottom, top))
    }
    return entry <= exit ? (entry, normal) : nil
  }

  /// Walks the grid cells under the ray and tests their two triangles.
  private func terrainHit(origin: SIMD3<Float>, direction: SIMD3<Float>, range: Float) -> Hit? {
    // Clip the ray to the grid's footprint.
    var start: Float = 0
    var end = range
    for (o, d, low, high) in [
      (origin.x, direction.x, terrain.origin.x, terrain.maximum.x),
      (origin.z, direction.z, terrain.origin.y, terrain.maximum.y),
    ] {
      if abs(d) < 1e-9 {
        if o < low || o > high { return nil }
        continue
      }
      let a = (low - o) / d
      let b = (high - o) / d
      start = max(start, min(a, b))
      end = min(end, max(a, b))
    }
    guard start <= end else { return nil }

    let size = terrain.cellSize
    let entry = origin + direction * start
    var column = min(max(Int((entry.x - terrain.origin.x) / size), 0), terrain.columns - 2)
    var row = min(max(Int((entry.z - terrain.origin.y) / size), 0), terrain.rows - 2)
    let stepColumn = direction.x > 0 ? 1 : -1
    let stepRow = direction.z > 0 ? 1 : -1
    let infinity = Float.greatestFiniteMagnitude
    let deltaX = abs(direction.x) < 1e-9 ? infinity : size / abs(direction.x)
    let deltaZ = abs(direction.z) < 1e-9 ? infinity : size / abs(direction.z)
    var nextX = infinity
    var nextZ = infinity
    if deltaX < infinity {
      let edge = terrain.origin.x + Float(column + (direction.x > 0 ? 1 : 0)) * size
      nextX = (edge - origin.x) / direction.x
    }
    if deltaZ < infinity {
      let edge = terrain.origin.y + Float(row + (direction.z > 0 ? 1 : 0)) * size
      nextZ = (edge - origin.z) / direction.z
    }

    while column >= 0, column < terrain.columns - 1, row >= 0, row < terrain.rows - 1 {
      if let distance = cellHit(column: column, row: row, origin: origin, direction: direction),
        distance <= range
      {
        let point = origin + direction * distance
        return Hit(
          distance: distance, normal: terrain.normal(x: point.x, z: point.z), surface: .sand)
      }
      if min(nextX, nextZ) > end { break }
      if nextX < nextZ {
        column += stepColumn
        nextX += deltaX
      } else {
        row += stepRow
        nextZ += deltaZ
      }
    }
    return nil
  }

  private func cellHit(
    column: Int, row: Int, origin: SIMD3<Float>, direction: SIMD3<Float>
  ) -> Float? {
    let p00 = terrain.position(column: column, row: row)
    let p10 = terrain.position(column: column + 1, row: row)
    let p01 = terrain.position(column: column, row: row + 1)
    let p11 = terrain.position(column: column + 1, row: row + 1)
    let first = Self.triangleHit(p00, p01, p10, origin: origin, direction: direction)
    let second = Self.triangleHit(p10, p01, p11, origin: origin, direction: direction)
    guard let first, let second else { return first ?? second }
    return min(first, second)
  }

  private static func triangleHit(
    _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>,
    origin: SIMD3<Float>, direction: SIMD3<Float>
  ) -> Float? {
    let tolerance: Float = 1e-5
    let ab = b - a
    let ac = c - a
    let p = simd_cross(direction, ac)
    let determinant = simd_dot(ab, p)
    guard abs(determinant) > 1e-9 else { return nil }
    let s = origin - a
    let u = simd_dot(s, p) / determinant
    let q = simd_cross(s, ab)
    let v = simd_dot(direction, q) / determinant
    guard u >= -tolerance, v >= -tolerance, u + v <= 1 + tolerance else { return nil }
    let distance = simd_dot(ac, q) / determinant
    return distance >= 0 ? distance : nil
  }
}
