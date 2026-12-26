import FMCore
import simd

/// Each half-metre cell holds one node: its centre, moved to the middle of a narrow passage
/// or pushed clear of nearby colliders by the enemy radius. Nodes are linked only if an enemy
/// can move straight between them, so a gap is used only when an enemy fits through it.
struct NavigationGrid: Sendable {
  private static let cellSize: Float = 0.5
  private static let radius = ActorMetrics.enemyRadius
  /// Overlap treated as touching.
  private static let tolerance: Float = 0.001
  private static let unreached = Int32.max
  /// How far the goal may move before the distance field is out of date.
  private static let goalTolerance: Float = 0.2
  /// Neighbour offsets `(column, row)`, straight ones first. Bit `i` of a link mask is the
  /// neighbour `offsets[i]`; `i ^ 1` is the way back.
  private static let offsets = [
    (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1),
  ]

  private let colliders: [Collider]
  private let colliderGrid: ColliderGrid
  private let origin: SIMD2<Float>
  private let columns: Int
  private let rows: Int
  private let openGround: [Bool]
  private var nodes: [SIMD2<Float>]
  private var links: [UInt8]
  private var distances: [Int32]
  private var queue: [Int]
  /// The goal of the current distance field.
  private(set) var goal: SIMD2<Float>?
  /// Places near the goal from which an enemy can attack it.
  private var attackSpots: [SIMD2<Float>] = []

  init(world: CollisionWorld) {
    let terrain = world.level.terrain
    let bounds = Self.walkableBounds(world)
    colliders = world.level.colliders
    colliderGrid = world.grid
    origin = bounds.origin
    columns = bounds.columns
    rows = bounds.rows
    let count = columns * rows

    var centers = [SIMD2<Float>](repeating: .zero, count: count)
    var ground = [Bool](repeating: true, count: count)
    for cell in 0..<count {
      let column = Float(cell % columns)
      let row = Float(cell / columns)
      let point = bounds.origin + (SIMD2(column, row) + 0.5) * Self.cellSize
      centers[cell] = point
      let height = terrain.height(x: point.x, z: point.y)
      ground[cell] = !world.isSteep(point) && !world.isTooDeep(height: height)
    }
    openGround = ground
    nodes = centers
    links = [UInt8](repeating: 0, count: count)
    distances = [Int32](repeating: Self.unreached, count: count)
    queue = [Int](repeating: 0, count: count)

    // Which colliders matter to each cell.
    var nearby = [[Int]](repeating: [], count: count)
    for (index, collider) in colliders.enumerated() {
      let (center, extent) = Self.extent(of: collider)
      // A node moves up to one cell and its links span one more.
      let margin = extent + Self.radius + 2 * Self.cellSize
      let low = (center - margin - origin) / Self.cellSize
      let high = (center + margin - origin) / Self.cellSize
      let firstColumn = max(Int(low.x), 0)
      let lastColumn = min(Int(high.x), columns - 1)
      let firstRow = max(Int(low.y), 0)
      let lastRow = min(Int(high.y), rows - 1)
      guard firstColumn <= lastColumn, firstRow <= lastRow else { continue }
      for row in firstRow...lastRow {
        for column in firstColumn...lastColumn {
          nearby[row * columns + column].append(index)
        }
      }
    }

    var open = ground
    for cell in 0..<count where open[cell] && !nearby[cell].isEmpty {
      if let node = freed(centers[cell], from: nearby[cell], terrain: terrain) {
        nodes[cell] = node
      } else {
        open[cell] = false
      }
    }

    for cell in 0..<count where open[cell] {
      let column = cell % columns
      let row = cell / columns
      // Every other offset; the way back is set at the same time.
      for direction in [0, 2, 4, 6] {
        let (dColumn, dRow) = Self.offsets[direction]
        let c = column + dColumn
        let r = row + dRow
        guard c >= 0, c < columns, r >= 0, r < rows else { continue }
        let other = r * columns + c
        // No diagonal steps past a corner of bad ground.
        guard open[other], ground[row * columns + c], ground[r * columns + column] else {
          continue
        }
        let start = nodes[cell]
        let end = nodes[other]
        func isClearOfAll(_ indices: [Int], skipping tested: [Int] = []) -> Bool {
          // Both lists are in ascending order.
          var next = 0
          for index in indices {
            while next < tested.count, tested[next] < index { next += 1 }
            if next < tested.count, tested[next] == index { continue }
            if !isClearOf(
              colliders[index], from: start, to: end, radius: Self.radius, terrain: terrain)
            {
              return false
            }
          }
          return true
        }
        // The two cells share most of their colliders; test each once.
        guard isClearOfAll(nearby[cell]) else { continue }
        guard isClearOfAll(nearby[other], skipping: nearby[cell]) else { continue }
        links[cell] |= 1 << direction
        links[other] |= 1 << (direction ^ 1)
      }
    }
  }

  /// The part of the terrain with ground that is not too deep to walk on, and a little
  /// beyond, on the cells a grid over the whole terrain would have. An island's sea then costs
  /// nothing.
  private static func walkableBounds(
    _ world: CollisionWorld
  ) -> (origin: SIMD2<Float>, columns: Int, rows: Int) {
    let terrain = world.level.terrain
    var low = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
    var high = -low
    for row in 0..<terrain.rows {
      for column in 0..<terrain.columns {
        let point = terrain.position(column: column, row: row)
        guard !world.isTooDeep(height: point.y) else { continue }
        low = simd_min(low, SIMD2(point.x, point.z))
        high = simd_max(high, SIMD2(point.x, point.z))
      }
    }
    if low.x > high.x { (low, high) = (terrain.origin, terrain.maximum) }
    let margin = terrain.cellSize + 2 * cellSize
    let first = simd_max((low - margin - terrain.origin) / cellSize, .zero).rounded(.down)
    let size = simd_min(high + margin, terrain.maximum) - terrain.origin
    let columns = max(Int((size.x / cellSize).rounded(.up)) - Int(first.x), 1)
    let rows = max(Int((size.y / cellSize).rounded(.up)) - Int(first.y), 1)
    return (terrain.origin + first * cellSize, columns, rows)
  }

  /// Pushes a cell's centre clear of colliders, or returns `nil` if no enemy fits there.
  private func freed(
    _ center: SIMD2<Float>, from indices: [Int], terrain: Heightfield
  ) -> SIMD2<Float>? {
    var point = centeredInPassage(center, between: indices, terrain: terrain) ?? center
    for _ in 0..<12 {
      var deepest: Float = 0
      for index in indices {
        let feet = terrain.height(x: point.x, z: point.y)
        guard
          CollisionWorld.blocks(colliders[index], feet: feet, height: ActorMetrics.enemyHeight),
          let push = CollisionWorld.separation(
            of: point, radius: Self.radius, from: colliders[index])
        else { continue }
        point += push
        deepest = max(deepest, simd_length(push))
      }
      if deepest <= Self.tolerance {
        return simd_distance(point, center) <= Self.cellSize ? point : nil
      }
    }
    return nil
  }

  /// If colliders close by on opposite sides leave room for an enemy, the point between
  /// them. Without this, pushing out of one jamb at a time misses a doorway's centre line.
  private func centeredInPassage(
    _ center: SIMD2<Float>, between indices: [Int], terrain: Heightfield
  ) -> SIMD2<Float>? {
    let feet = terrain.height(x: center.x, z: center.y)
    let reach = Self.radius + Self.cellSize
    let sides = indices.compactMap { index -> (offset: SIMD2<Float>, distance: Float)? in
      let collider = colliders[index]
      guard CollisionWorld.blocks(collider, feet: feet, height: ActorMetrics.enemyHeight),
        let push = CollisionWorld.separation(of: center, radius: reach, from: collider)
      else { return nil }
      // The push ends `reach` away from the surface, so this leads back to its nearest point.
      let distance = reach - simd_length(push)
      guard distance > 0 else { return nil }
      return (simd_normalize(push) * -distance, distance)
    }.sorted { $0.distance < $1.distance }

    guard let first = sides.first,
      let second = sides.first(where: { simd_dot($0.offset, first.offset) < 0 })
    else { return nil }
    let across = second.offset - first.offset
    let width = simd_length(across)
    guard width >= 2 * Self.radius - Self.tolerance, width < 2 * Self.radius + Self.cellSize
    else { return nil }
    let axis = across / width
    return center + axis * simd_dot((first.offset + second.offset) / 2, axis)
  }

  /// The half sides of the upright rectangle round a collider's footprint.
  private static func extent(of collider: Collider) -> (center: SIMD2<Float>, half: SIMD2<Float>) {
    switch collider.shape {
    case .box(let center, let half, let yaw):
      let c = abs(cos(yaw))
      let s = abs(sin(yaw))
      return (SIMD2(center.x, center.z), SIMD2(c * half.x + s * half.z, s * half.x + c * half.z))
    case .cylinder(let base, let radius, _):
      return (SIMD2(base.x, base.z), SIMD2(repeating: radius))
    }
  }

  private static func footprint(of collider: Collider) -> (center: SIMD2<Float>, reach: Float) {
    ColliderGrid.footprint(of: collider)
  }

  /// Whether a circle can move straight from `start` to `end` without touching `collider`.
  private func isClearOf(
    _ collider: Collider, from start: SIMD2<Float>, to end: SIMD2<Float>, radius: Float,
    terrain: Heightfield
  ) -> Bool {
    let (center, reach) = Self.footprint(of: collider)
    let limit = radius - Self.tolerance
    let span = reach + limit
    guard Self.distance(from: center, toSegment: start, end) < span,
      Self.footprint(of: collider, touches: start, end, within: limit)
    else { return true }

    // The ground may rise and fall along the line, so test the collider's height range
    // against the feet at each place where the circle would overlap it.
    let along = end - start
    let length = simd_length(along)
    let nearest =
      length > 0 ? min(max(simd_dot(center - start, along) / (length * length), 0), 1) : 0
    let halfSpan = length > 0 ? span / length : 0
    let first = max(nearest - halfSpan, 0)
    let last = min(nearest + halfSpan, 1)
    let samples = max(Int(((last - first) * length / 0.2).rounded(.up)), 1)
    func blocks(at point: SIMD2<Float>) -> Bool {
      CollisionWorld.blocks(
        collider, feet: terrain.height(x: point.x, z: point.y), height: ActorMetrics.enemyHeight)
    }
    var overlapped = false
    for sample in 0...samples {
      let point = start + along * lerp(first, last, Float(sample) / Float(samples))
      guard CollisionWorld.separation(of: point, radius: radius, from: collider) != nil else {
        continue
      }
      overlapped = true
      if blocks(at: point) { return false }
    }
    // A graze between two samples.
    return overlapped || !blocks(at: start + along * nearest)
  }

  /// Whether a segment passes closer than `limit` to the collider's footprint, given that it
  /// passes within the footprint's bounding circle grown by `limit`.
  private static func footprint(
    of collider: Collider, touches start: SIMD2<Float>, _ end: SIMD2<Float>, within limit: Float
  ) -> Bool {
    guard case .box(let center, let half, let yaw) = collider.shape else { return true }
    // In the box's own frame.
    let c = cos(yaw)
    let s = sin(yaw)
    func local(_ point: SIMD2<Float>) -> SIMD2<Float> {
      let offset = point - SIMD2(center.x, center.z)
      return SIMD2(c * offset.x - s * offset.y, s * offset.x + c * offset.y)
    }
    return segment(local(start), local(end), comesWithin: limit, of: SIMD2(half.x, half.z))
  }

  private static func distance(
    from point: SIMD2<Float>, toSegment start: SIMD2<Float>, _ end: SIMD2<Float>
  ) -> Float {
    let along = end - start
    let lengthSquared = simd_length_squared(along)
    let t = lengthSquared > 0 ? simd_dot(point - start, along) / lengthSquared : 0
    return simd_distance(point, start + along * min(max(t, 0), 1))
  }

  /// Whether a segment passes closer than `limit` to the rectangle of `half` extents.
  private static func segment(
    _ start: SIMD2<Float>, _ end: SIMD2<Float>, comesWithin limit: Float, of half: SIMD2<Float>
  ) -> Bool {
    // Does it cross the rectangle?
    var entry: Float = 0
    var exit: Float = 1
    let along = end - start
    var crosses = true
    for axis in 0..<2 {
      if abs(along[axis]) < 1e-9 {
        if abs(start[axis]) > half[axis] { crosses = false }
        continue
      }
      let a = (-half[axis] - start[axis]) / along[axis]
      let b = (half[axis] - start[axis]) / along[axis]
      entry = max(entry, min(a, b))
      exit = min(exit, max(a, b))
    }
    if crosses, entry <= exit { return true }
    // Otherwise the closest points include an end of the segment or a corner.
    for point in [start, end] where simd_distance(point, simd_clamp(point, -half, half)) < limit {
      return true
    }
    let corners = [half, -half, SIMD2(half.x, -half.y), SIMD2(-half.x, half.y)]
    return corners.contains { distance(from: $0, toSegment: start, end) < limit }
  }

  /// Steps along the current path from `point` to the goal, or `nil` if there is none.
  func pathSteps(from point: SIMD2<Float>) -> Int? {
    let distance = distances[cell(at: point)]
    return distance == Self.unreached ? nil : Int(distance)
  }

  func cell(at point: SIMD2<Float>) -> Int {
    let scaled = (point - origin) / Self.cellSize
    let column = min(max(Int(scaled.x), 0), columns - 1)
    let row = min(max(Int(scaled.y), 0), rows - 1)
    return row * columns + column
  }

  /// The cells up to `reach` cells away from `cell`, itself included.
  private func cells(around cell: Int, reach: Int) -> [Int] {
    let column = cell % columns
    let row = cell / columns
    var result: [Int] = []
    for r in max(row - reach, 0)...min(row + reach, rows - 1) {
      for c in max(column - reach, 0)...min(column + reach, columns - 1) {
        result.append(r * columns + c)
      }
    }
    return result
  }

  /// Whether the goal has moved enough to need a new distance field.
  func isStale(for newGoal: SIMD2<Float>) -> Bool {
    guard let goal else { return true }
    return simd_distance(goal, newGoal) > Self.goalTolerance
  }

  /// Drops the field, so that a new match does not depend on the one before.
  mutating func forgetGoal() {
    goal = nil
    attackSpots = []
    distances.withUnsafeMutableBufferPointer { $0.update(repeating: Self.unreached) }
  }

  /// Recomputes the distance field towards `goal`, which an enemy can attack from
  /// `attackRange` away.
  mutating func setGoal(_ goal: SIMD2<Float>, attackRange: Float, world: CollisionWorld) {
    self.goal = goal
    let terrain = world.level.terrain
    let range = max(attackRange - Self.goalTolerance, 0)
    let around = cells(around: cell(at: goal), reach: Int((range / Self.cellSize).rounded(.up)) + 2)
      .filter { links[$0] != 0 }
    // Only colliders this close can matter to the checks below; skipping the rest keeps them
    // cheap.
    var level = world.level
    level.colliders = colliders.filter { collider in
      let (center, reach) = Self.footprint(of: collider)
      return simd_distance(center, goal) < reach + range + 4 * Self.cellSize
    }
    let local = CollisionWorld(level: level)
    attackSpots = findAttackSpots(for: goal, range: range, nodes: around, world: local)

    // Seed the nodes that lead straight to a place to attack from.
    var seeds = around.filter { seed in
      attackSpots.contains { spot in
        simd_distance(nodes[seed], spot) < 2 * Self.cellSize
          && hasClearLine(from: nodes[seed], to: spot, among: level.colliders, terrain: terrain)
      }
    }
    // None: get as close as possible on the goal's side of any wall.
    if seeds.isEmpty {
      seeds = cells(around: cell(at: goal), reach: 2).filter { seed in
        links[seed] != 0
          && isClear(
            from: goal, to: nodes[seed], radius: 0.1, among: level.colliders, terrain: terrain)
      }
    }
    let steps = Self.offsets.map { $0.1 * columns + $0.0 }
    // Raw buffers keep this affordable in unoptimised builds.
    distances.withUnsafeMutableBufferPointer { distances in
      queue.withUnsafeMutableBufferPointer { queue in
        links.withUnsafeBufferPointer { links in
          steps.withUnsafeBufferPointer { steps in
            distances.update(repeating: Self.unreached)
            var tail = 0
            for seed in seeds {
              distances[seed] = 0
              queue[tail] = seed
              tail += 1
            }
            var head = 0
            while head < tail {
              let current = queue[head]
              head &+= 1
              var mask = links[current]
              let next = distances[current] &+ 1
              while mask != 0 {
                let other = current &+ steps[mask.trailingZeroBitCount]
                mask &= mask &- 1
                if distances[other] == Self.unreached {
                  distances[other] = next
                  queue[tail] = other
                  tail &+= 1
                }
              }
            }
          }
        }
      }
    }
  }

  /// Nodes and points on rings around the goal where an enemy fits, is within `range` and
  /// can see the goal.
  private func findAttackSpots(
    for goal: SIMD2<Float>, range: Float, nodes around: [Int], world: CollisionWorld
  ) -> [SIMD2<Float>] {
    let terrain = world.level.terrain
    func chest(_ point: SIMD2<Float>) -> SIMD3<Float> {
      SIMD3(point.x, terrain.height(x: point.x, z: point.y) + 1.2, point.y)
    }
    var candidates = around.map { nodes[$0] }
    for scale in [Float(0.7), 0.85, 1] {
      for step in 0..<32 {
        let angle = Float(step) / 32 * 2 * .pi
        candidates.append(goal + SIMD2(cos(angle), sin(angle)) * range * scale)
      }
    }
    return candidates.filter { point in
      simd_distance(point, goal) <= range && openGround[cell(at: point)]
        && isClear(
          from: point, to: point, radius: Self.radius, among: world.level.colliders,
          terrain: terrain)
        && world.isVisible(chest(goal), from: chest(point))
    }
  }

  private func isClear(
    from start: SIMD2<Float>, to end: SIMD2<Float>, radius: Float, among candidates: [Collider],
    terrain: Heightfield
  ) -> Bool {
    candidates.allSatisfy {
      isClearOf($0, from: start, to: end, radius: radius, terrain: terrain)
    }
  }

  /// Whether an enemy can walk in a straight line between two points.
  func hasClearLine(
    from start: SIMD2<Float>, to end: SIMD2<Float>, among candidates: [Collider]? = nil,
    terrain: Heightfield
  ) -> Bool {
    let offset = end - start
    let samples = max(Int((simd_length(offset) / (Self.cellSize * 0.5)).rounded(.up)), 1)
    let isGroundOpen = (1..<max(samples, 2)).allSatisfy { sample in
      openGround[cell(at: start + offset * (Float(sample) / Float(samples)))]
    }
    guard isGroundOpen else { return false }
    if let candidates {
      return isClear(
        from: start, to: end, radius: Self.radius, among: candidates, terrain: terrain)
    }
    return colliderGrid.allSatisfy(along: start, end, margin: Self.radius) {
      isClearOf(colliders[$0], from: start, to: end, radius: Self.radius, terrain: terrain)
    }
  }

  /// The next node along the path from `cell`, or `nil` at its end.
  private func successor(of cell: Int) -> Int? {
    var best: Int?
    var bestDistance = distances[cell]
    for (direction, offset) in Self.offsets.enumerated() where links[cell] & (1 << direction) != 0 {
      let other = cell + offset.1 * columns + offset.0
      if distances[other] < bestDistance {
        best = other
        bestDistance = distances[other]
      }
    }
    return best
  }

  /// The point to head for from `position` to reach the goal, or `nil` if no path leads
  /// there. At the end of a path that offers no place to attack from, this is its last node.
  func waypoint(from position: SIMD2<Float>, terrain: Heightfield) -> SIMD2<Float>? {
    // Close by: go to the nearest place to attack from. Walking towards it keeps it nearest.
    let close = attackSpots.map { (spot: $0, distance: simd_distance($0, position)) }
      .filter { $0.distance < 4 * Self.cellSize }
      .sorted { $0.distance < $1.distance }
    if let nearest = close.first(where: {
      hasClearLine(from: position, to: $0.spot, terrain: terrain)
    }) {
      return nearest.spot
    }

    // Join the path at the best node that can be walked to directly.
    let own = cell(at: position)
    var candidates = cells(around: own, reach: 1).filter { distances[$0] != Self.unreached }
    candidates.sort { (distances[$0], $0) < (distances[$1], $1) }
    var current: Int
    if let visible = candidates.first(where: {
      hasClearLine(from: position, to: nodes[$0], terrain: terrain)
    }) {
      current = visible
    } else {
      let wider = cells(around: own, reach: 2).filter { distances[$0] != Self.unreached }
      guard
        let nearest = wider.min(by: {
          simd_distance_squared(nodes[$0], position) < simd_distance_squared(nodes[$1], position)
        })
      else { return nil }
      current = nearest
    }
    // Already there: go on to the next one.
    if simd_distance(nodes[current], position) < 0.1 {
      current = successor(of: current) ?? current
    }
    // Cut the path short where a later node is in a straight line.
    var waypoint = nodes[current]
    for _ in 0..<8 {
      guard let next = successor(of: current),
        hasClearLine(from: position, to: nodes[next], terrain: terrain)
      else { break }
      current = next
      waypoint = nodes[current]
    }
    return waypoint
  }
}
