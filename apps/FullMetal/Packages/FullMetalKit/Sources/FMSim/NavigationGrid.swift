import FMCore
import simd

/// Each half-metre cell holds a node for every floor over it: its centre, moved to the middle
/// of a narrow passage or pushed clear of nearby obstacles by the enemy radius. Nodes are
/// linked only if an enemy can walk straight between them, so a gap is used only when an enemy
/// fits through it, and floors join only by stairs and ramps.
///
/// The first `columns * rows` nodes are the lowest floor of each cell; the others follow,
/// cell by cell.
struct NavigationGrid: Sendable {
  private static let cellSize: Float = 0.5
  private static let radius = ActorMetrics.enemyRadius
  /// Overlap treated as touching.
  private static let tolerance: Float = 0.001
  private static let unreached = Int32.max
  /// How far the goal may move before the distance field is out of date.
  private static let goalTolerance: Float = 0.2
  private static let goalHeightTolerance: Float = 0.4
  /// Spacing of the places where the ground is sampled along a line: over terrain alone, and
  /// where there are slabs.
  private static let sampleSpacing: Float = 0.25
  private static let slabSampleSpacing: Float = 0.125
  /// A rise between two samples beyond what a walkable slope gives is a step up or down.
  private static let largestSlopeRise: Float = 0.11
  /// The tallest such step that a route may rely on. Less than a step, because a tick lands
  /// somewhere past the edge, which on a slope is higher again.
  private static let plannedStep = ActorMetrics.stepHeight - 0.05
  /// Heights of neighbouring nodes differ by no more than this.
  private static let largestRise: Float = 1
  private static let step = ActorMetrics.stepHeight
  /// Neighbour offsets `(column, row)`, straight ones first. Bit `i` of a link mask is the
  /// neighbour `offsets[i]`; `i ^ 1` is the way back.
  private static let offsets = [
    (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1),
  ]

  /// What the tests need of a collider, worked out once.
  private struct Shadow {
    /// The bounding circle of its footprint.
    var center: SIMD2<Float>
    var reach: Float
    var low: Float
    var high: Float
    /// The half sides and the cosine and sine of the yaw of a box; `nil` for a cylinder.
    var box: (half: SIMD2<Float>, cos: Float, sin: Float)?

    init(_ collider: Collider) {
      (center, reach) = ColliderGrid.footprint(of: collider)
      switch collider.shape {
      case .box(let middle, let half, let yaw):
        low = middle.y - half.y
        high = middle.y + half.y
        box = (SIMD2(half.x, half.z), cos(yaw), sin(yaw))
      case .cylinder(let base, _, let height):
        low = base.y
        high = base.y + height
      }
    }
  }

  private let colliders: [Collider]
  private let shadows: [Shadow]
  private let colliderGrid: ColliderGrid
  private let origin: SIMD2<Float>
  private let columns: Int
  private let rows: Int
  private let openGround: [Bool]
  /// Nodes above the lowest of cell `c` are `upper[c]..<upper[c + 1]`.
  private var upper: [Int]
  private var nodes: [SIMD2<Float>]
  private var heights: [Float]
  /// Bit `i` says that there is a way to the node `neighbours[node * 8 + i]`.
  private var links: [UInt8]
  private var neighbours: [Int32]
  private var distances: [Int32]
  private var queue: [Int]
  /// The goal of the current distance field.
  private(set) var goal: SIMD3<Float>?
  /// Places near the goal from which an enemy can attack it.
  private var attackSpots: [SIMD3<Float>] = []

  init(world: CollisionWorld) {
    let terrain = world.level.terrain
    let bounds = Self.walkableBounds(world)
    colliders = world.level.colliders
    shadows = colliders.map(Shadow.init)
    colliderGrid = world.grid
    origin = bounds.origin
    columns = bounds.columns
    rows = bounds.rows
    let count = columns * rows

    var centers = [SIMD2<Float>](repeating: .zero, count: count)
    var terrainHeights = [Float](repeating: 0, count: count)
    var ground = [Bool](repeating: true, count: count)
    for cell in 0..<count {
      let column = Float(cell % columns)
      let row = Float(cell / columns)
      let point = bounds.origin + (SIMD2(column, row) + 0.5) * Self.cellSize
      centers[cell] = point
      let height = terrain.height(x: point.x, z: point.y)
      terrainHeights[cell] = height
      ground[cell] = !world.isSteep(point) && !world.isTooDeep(height: height)
    }
    openGround = ground

    // Which colliders and slabs matter to each cell.
    var nearby = [[Int]](repeating: [], count: count)
    for (index, collider) in colliders.enumerated() {
      let (center, extent) = Self.extent(of: collider)
      Self.forEachCell(
        from: center - extent, to: center + extent, origin: bounds.origin, columns: bounds.columns,
        rows: bounds.rows
      ) { nearby[$0].append(index) }
    }
    let prisms = world.slabs.prisms
    var nearSlabs = [[Int32]](repeating: [], count: count)
    var floors = [[Int32]](repeating: [], count: count)
    for (index, prism) in prisms.enumerated() {
      let margin = Self.radius + 2 * Self.cellSize
      Self.forEachCell(
        from: prism.low, to: prism.high, origin: bounds.origin, columns: bounds.columns,
        rows: bounds.rows
      ) { cell in
        let outside = prism.outside(centers[cell])
        guard outside < margin else { return }
        nearSlabs[cell].append(Int32(index))
        if outside <= Slab.edgeTolerance, prism.slab.isWalkable {
          floors[cell].append(Int32(index))
        }
      }
    }

    // The floors over each cell, lowest first, and the slab each one is, or -1 for terrain.
    heights = terrainHeights
    var floorSlab = [Int32](repeating: -1, count: count)
    upper = [Int](repeating: count, count: count + 1)
    var upperHeights: [Float] = []
    var upperSlab: [Int32] = []
    for cell in 0..<count {
      upper[cell] = count + upperHeights.count
      guard !floors[cell].isEmpty else { continue }
      let lowest = terrainHeights[cell]
      var found: [(height: Float, slab: Int32)] = [(lowest, -1)]
      for index in floors[cell] {
        let height = prisms[Int(index)].height(centers[cell])
        if height > lowest + 0.001 { found.append((height, index)) }
      }
      found.sort { ($0.height, $0.slab) < ($1.height, $1.slab) }
      // A floor within a step below another is never stood on.
      var kept: [(height: Float, slab: Int32)] = []
      for (i, floor) in found.enumerated()
      where i == found.count - 1 || found[i + 1].height > floor.height + Self.step {
        kept.append(floor)
      }
      heights[cell] = kept[0].height
      floorSlab[cell] = kept[0].slab
      for floor in kept.dropFirst() {
        upperHeights.append(floor.height)
        upperSlab.append(floor.slab)
      }
    }
    upper[count] = count + upperHeights.count
    heights += upperHeights
    floorSlab += upperSlab
    let total = heights.count

    nodes = centers
    nodes.reserveCapacity(total)
    var cellOfUpper = [Int](repeating: 0, count: total - count)
    for cell in 0..<count {
      for node in upper[cell]..<upper[cell + 1] {
        nodes.append(centers[cell])
        cellOfUpper[node - count] = cell
      }
    }
    links = [UInt8](repeating: 0, count: total)
    neighbours = [Int32](repeating: -1, count: total * 8)
    distances = [Int32](repeating: Self.unreached, count: total)
    queue = [Int](repeating: 0, count: total)

    // Move nodes clear of what is in their way, noting which slabs those are.
    var open = [Bool](repeating: false, count: total)
    var walls = [[Int32]](repeating: [], count: total)
    for node in 0..<total {
      let cell = node < count ? node : cellOfUpper[node - count]
      let height = heights[node]
      if node < count, floorSlab[node] < 0, !ground[cell] { continue }
      for index in nearSlabs[cell] {
        let prism = prisms[Int(index)]
        if prism.highestTop > height, prism.highestTop > height + Self.step - 0.3,
          prism.lowestTop - prism.slab.thickness < height + ActorMetrics.enemyHeight + 0.3
        {
          walls[node].append(index)
        }
      }
      if nearby[cell].isEmpty, walls[node].isEmpty {
        open[node] = true
      } else if let found = freed(
        centers[cell], feet: height, from: nearby[cell], walls: walls[node], world: world)
      {
        nodes[node] = found.point
        heights[node] = found.feet
        open[node] = true
      }
    }

    for node in 0..<total where open[node] {
      let cell = node < count ? node : cellOfUpper[node - count]
      let column = cell % columns
      let row = cell / columns
      // Every other offset; the way back is set at the same time.
      for direction in [0, 2, 4, 6] {
        let (dColumn, dRow) = Self.offsets[direction]
        let c = column + dColumn
        let r = row + dRow
        guard c >= 0, c < columns, r >= 0, r < rows else { continue }
        let otherCell = r * columns + c
        var other = otherCell
        var next = upper[otherCell]
        while true {
          if open[other], abs(heights[other] - heights[node]) <= Self.largestRise,
            links[other] & (1 << (direction ^ 1)) == 0,
            connects(
              node, other, cell, otherCell, nearby: nearby, walls: walls, floorSlab: floorSlab,
              world: world)
          {
            links[node] |= 1 << direction
            links[other] |= 1 << (direction ^ 1)
            neighbours[node * 8 + direction] = Int32(other)
            neighbours[other * 8 + (direction ^ 1)] = Int32(node)
            break
          }
          guard next < upper[otherCell + 1] else { break }
          other = next
          next += 1
        }
      }
    }
  }

  /// Calls `body` with every cell that the rectangle, grown by the reach of a node and its
  /// links, covers.
  private static func forEachCell(
    from low: SIMD2<Float>, to high: SIMD2<Float>, origin: SIMD2<Float>, columns: Int, rows: Int,
    _ body: (Int) -> Void
  ) {
    // A node moves up to one cell and its links span one more.
    let margin = radius + 2 * cellSize
    let first = (low - margin - origin) / cellSize
    let last = (high + margin - origin) / cellSize
    let firstColumn = max(Int(first.x), 0)
    let lastColumn = min(Int(last.x), columns - 1)
    let firstRow = max(Int(first.y), 0)
    let lastRow = min(Int(last.y), rows - 1)
    guard firstColumn <= lastColumn, firstRow <= lastRow else { return }
    for row in firstRow...lastRow {
      for column in firstColumn...lastColumn {
        body(row * columns + column)
      }
    }
  }

  /// Whether an enemy can walk straight between two nodes of neighbouring cells.
  private func connects(
    _ node: Int, _ other: Int, _ cell: Int, _ otherCell: Int, nearby: [[Int]], walls: [[Int32]],
    floorSlab: [Int32], world: CollisionWorld
  ) -> Bool {
    let terrain = world.level.terrain
    let start = nodes[node]
    let end = nodes[other]
    let from = heights[node]
    let to = heights[other]
    let onTerrain = floorSlab[node] < 0 && floorSlab[other] < 0
    if onTerrain {
      // No diagonal steps past a corner of bad ground.
      let column = cell % columns
      let row = cell / columns
      guard openGround[row * columns + otherCell % columns],
        openGround[otherCell / columns * columns + column]
      else { return false }
    }
    // On the same slab, or on terrain, nothing lies between but obstacles.
    if floorSlab[node] != floorSlab[other] {
      // Walking there must end on the other node's floor, not under or over it.
      guard
        let arrived = walkedHeight(from: SIMD3(start.x, from, start.y), to: end, world: world),
        abs(arrived - to) <= 0.1
      else { return false }
    }

    func isClearOfAll(_ indices: [Int], skipping tested: [Int] = []) -> Bool {
      // Both lists are in ascending order.
      var next = 0
      for index in indices {
        while next < tested.count, tested[next] < index { next += 1 }
        if next < tested.count, tested[next] == index { continue }
        // Most colliders are far to one side of the link, or on a floor above or below it.
        // Terrain may rise or fall a little between the ends.
        let shadow = shadows[index]
        let slack: Float = onTerrain ? 0.5 : 0
        if shadow.high <= min(from, to) - slack
          || shadow.low >= max(from, to) + ActorMetrics.enemyHeight + slack
        {
          continue
        }
        let clear =
          onTerrain
          ? isClearOf(index, from: start, to: end, radius: Self.radius) {
            terrain.height(x: start.x + (end.x - start.x) * $0, z: start.y + (end.y - start.y) * $0)
          }
          : isClearOf(index, from: start, to: end, radius: Self.radius) {
            lerp(from, to, $0)
          }
        if !clear { return false }
      }
      return true
    }
    // The two cells share most of their colliders; test each once.
    guard isClearOfAll(nearby[cell]), isClearOfAll(nearby[otherCell], skipping: nearby[cell])
    else { return false }

    guard !walls[node].isEmpty || !walls[other].isEmpty else { return true }
    let samples = 5
    return (0...samples).allSatisfy { sample in
      let t = Float(sample) / Float(samples)
      let point = start + (end - start) * t
      let feet = lerp(from, to, t)
      func isClear(of index: Int32) -> Bool {
        !world.slabs.prisms[Int(index)].obstructs(
          point, radius: Self.radius - Self.tolerance, feet: feet, height: ActorMetrics.enemyHeight)
      }
      return walls[node].allSatisfy(isClear) && walls[other].allSatisfy(isClear)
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
    for prism in world.slabs.prisms {
      low = simd_min(low, simd_max(prism.low, terrain.origin))
      high = simd_max(high, simd_min(prism.high, terrain.maximum))
    }
    if low.x > high.x { (low, high) = (terrain.origin, terrain.maximum) }
    let margin = terrain.cellSize + 2 * cellSize
    let first = simd_max((low - margin - terrain.origin) / cellSize, .zero).rounded(.down)
    let size = simd_min(high + margin, terrain.maximum) - terrain.origin
    let columns = max(Int((size.x / cellSize).rounded(.up)) - Int(first.x), 1)
    let rows = max(Int((size.y / cellSize).rounded(.up)) - Int(first.y), 1)
    return (terrain.origin + first * cellSize, columns, rows)
  }

  /// The push that takes a circle out of obstacle number `i`: the colliders in `indices`,
  /// then the slabs in `walls`. `nil` if that one is not in its way.
  private func push(
    _ i: Int, at point: SIMD2<Float>, radius: Float, feet: Float, from indices: [Int],
    walls: [Int32], world: CollisionWorld
  ) -> SIMD2<Float>? {
    let height = ActorMetrics.enemyHeight
    if i < indices.count {
      let collider = colliders[indices[i]]
      guard CollisionWorld.blocks(collider, feet: feet, height: height) else { return nil }
      return CollisionWorld.separation(of: point, radius: radius, from: collider)
    }
    let prism = world.slabs.prisms[Int(walls[i - indices.count])]
    guard prism.obstructs(point, radius: radius, feet: feet, height: height) else { return nil }
    return prism.separation(of: point, radius: radius)
  }

  /// Pushes a cell's centre clear of obstacles, or returns `nil` if no enemy fits there.
  private func freed(
    _ center: SIMD2<Float>, feet: Float, from indices: [Int], walls: [Int32],
    world: CollisionWorld
  ) -> (point: SIMD2<Float>, feet: Float)? {
    var point =
      centeredInPassage(center, feet: feet, from: indices, walls: walls, world: world) ?? center
    var height = world.ground(point, feet: feet)
    for _ in 0..<12 {
      var deepest: Float = 0
      for i in 0..<indices.count + walls.count {
        guard
          let push = push(
            i, at: point, radius: Self.radius, feet: height, from: indices, walls: walls,
            world: world)
        else { continue }
        point += push
        height = world.ground(point, feet: height)
        deepest = max(deepest, simd_length(push))
      }
      if deepest <= Self.tolerance {
        // Not pushed off the floor it was meant for.
        guard simd_distance(point, center) <= Self.cellSize, abs(height - feet) <= Self.step + 0.2
        else { return nil }
        return (point, height)
      }
    }
    return nil
  }

  /// If obstacles close by on opposite sides leave room for an enemy, the point between
  /// them. Without this, pushing out of one jamb at a time misses a doorway's centre line.
  private func centeredInPassage(
    _ center: SIMD2<Float>, feet: Float, from indices: [Int], walls: [Int32],
    world: CollisionWorld
  ) -> SIMD2<Float>? {
    let reach = Self.radius + Self.cellSize
    let sides = (0..<indices.count + walls.count).compactMap {
      i -> (offset: SIMD2<Float>, distance: Float)? in
      guard
        let push = push(
          i, at: center, radius: reach, feet: feet, from: indices, walls: walls, world: world)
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

  /// Whether a circle can move straight from `start` to `end` without touching `collider`.
  /// `feet` gives the height of the feet at each part, 0...1, of the way.
  private func isClearOf(
    _ index: Int, from start: SIMD2<Float>, to end: SIMD2<Float>, radius: Float,
    feet: (Float) -> Float
  ) -> Bool {
    let shadow = shadows[index]
    let (center, reach) = (shadow.center, shadow.reach)
    let limit = radius - Self.tolerance
    let span = reach + limit
    guard Self.distance(from: center, toSegment: start, end) < span,
      Self.footprint(of: shadow, touches: start, end, within: limit)
    else { return true }
    let collider = colliders[index]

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
    func blocks(at t: Float) -> Bool {
      CollisionWorld.blocks(collider, feet: feet(t), height: ActorMetrics.enemyHeight)
    }
    var overlapped = false
    for sample in 0...samples {
      let t = lerp(first, last, Float(sample) / Float(samples))
      let point = start + along * t
      guard CollisionWorld.separation(of: point, radius: radius, from: collider) != nil else {
        continue
      }
      overlapped = true
      if blocks(at: t) { return false }
    }
    // A graze between two samples.
    return overlapped || !blocks(at: nearest)
  }

  /// Whether a segment passes closer than `limit` to the collider's footprint, given that it
  /// passes within the footprint's bounding circle grown by `limit`.
  private static func footprint(
    of shadow: Shadow, touches start: SIMD2<Float>, _ end: SIMD2<Float>, within limit: Float
  ) -> Bool {
    guard let (half, c, s) = shadow.box else { return true }
    // In the box's own frame.
    func local(_ point: SIMD2<Float>) -> SIMD2<Float> {
      let offset = point - shadow.center
      return SIMD2(c * offset.x - s * offset.y, s * offset.x + c * offset.y)
    }
    return segment(local(start), local(end), comesWithin: limit, of: half)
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

  /// The nodes over `cell`, lowest first.
  private func forEachNode(in cell: Int, _ body: (Int) -> Void) {
    body(cell)
    for node in upper[cell]..<upper[cell + 1] { body(node) }
  }

  private func position(_ node: Int) -> SIMD3<Float> {
    SIMD3(nodes[node].x, heights[node], nodes[node].y)
  }

  /// The floor nearest in height to `position` among those of its cell.
  private func node(at position: SIMD3<Float>) -> Int {
    var best = cell(at: SIMD2(position.x, position.z))
    forEachNode(in: best) {
      if abs(heights[$0] - position.y) < abs(heights[best] - position.y) { best = $0 }
    }
    return best
  }

  /// Roughly how far an enemy at `position` has to walk to the goal, or `nil` if no path
  /// leads there.
  func walkingDistance(from position: SIMD3<Float>) -> Float? {
    pathSteps(from: position).map { Float($0) * Self.cellSize }
  }

  /// Steps along the current path from `position` to the goal, or `nil` if there is none.
  func pathSteps(from position: SIMD3<Float>) -> Int? {
    let distance = distances[node(at: position)]
    return distance == Self.unreached ? nil : Int(distance)
  }

  func cell(at point: SIMD2<Float>) -> Int {
    let scaled = (point - origin) / Self.cellSize
    let column = min(max(Int(scaled.x), 0), columns - 1)
    let row = min(max(Int(scaled.y), 0), rows - 1)
    return row * columns + column
  }

  /// The nodes of the cells up to `reach` cells from `point`, whose floor is within `rise` of
  /// its height.
  private func nodes(around point: SIMD3<Float>, reach: Int, rise: Float) -> [Int] {
    let center = cell(at: SIMD2(point.x, point.z))
    let column = center % columns
    let row = center / columns
    var result: [Int] = []
    for r in max(row - reach, 0)...min(row + reach, rows - 1) {
      for c in max(column - reach, 0)...min(column + reach, columns - 1) {
        forEachNode(in: r * columns + c) {
          if abs(heights[$0] - point.y) <= rise { result.append($0) }
        }
      }
    }
    return result
  }

  /// Whether the goal has moved enough to need a new distance field.
  func isStale(for newGoal: SIMD3<Float>) -> Bool {
    guard let goal else { return true }
    return simd_distance(SIMD2(goal.x, goal.z), SIMD2(newGoal.x, newGoal.z)) > Self.goalTolerance
      || abs(goal.y - newGoal.y) > Self.goalHeightTolerance
  }

  /// Drops the field, so that a new match does not depend on the one before.
  mutating func forgetGoal() {
    goal = nil
    attackSpots = []
    distances.withUnsafeMutableBufferPointer { $0.update(repeating: Self.unreached) }
  }

  /// Recomputes the distance field towards `goal`, a place on the ground, which an enemy can
  /// attack from `attackRange` away and `attackHeight` above or below.
  mutating func setGoal(
    _ goal: SIMD3<Float>, attackRange: Float, attackHeight: Float = 1, world: CollisionWorld
  ) {
    self.goal = goal
    let range = max(attackRange - Self.goalTolerance, 0)
    let around = nodes(
      around: goal, reach: Int((range / Self.cellSize).rounded(.up)) + 2, rise: attackHeight
    ).filter { links[$0] != 0 }
    attackSpots = findAttackSpots(
      for: goal, range: range, height: attackHeight, nodes: around, world: world)

    // Seed the nodes that lead straight to a place to attack from.
    var seeds = around.filter { seed in
      attackSpots.contains { spot in
        simd_distance(nodes[seed], SIMD2(spot.x, spot.z)) < 2 * Self.cellSize
          && hasClearLine(from: position(seed), to: spot, world: world)
      }
    }
    // None: get as close as possible on the goal's side of any wall.
    if seeds.isEmpty {
      seeds = nodes(around: goal, reach: 2, rise: attackHeight).filter { seed in
        links[seed] != 0 && isOpenWay(from: goal, to: position(seed), world: world)
      }
    }
    // Raw buffers keep this affordable in unoptimised builds.
    distances.withUnsafeMutableBufferPointer { distances in
      queue.withUnsafeMutableBufferPointer { queue in
        links.withUnsafeBufferPointer { links in
          neighbours.withUnsafeBufferPointer { neighbours in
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
                let other = Int(neighbours[current &* 8 &+ mask.trailingZeroBitCount])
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

  /// Whether nothing solid stands between two places close together.
  private func isOpenWay(
    from start: SIMD3<Float>, to end: SIMD3<Float>, world: CollisionWorld
  ) -> Bool {
    let chest = SIMD3<Float>(0, 1.2, 0)
    let flatStart = SIMD2(start.x, start.z)
    let flatEnd = SIMD2(end.x, end.z)
    return world.isVisible(end + chest, from: start + chest)
      && colliderGrid.allSatisfy(along: flatStart, flatEnd, margin: 0.1) {
        isClearOf($0, from: flatStart, to: flatEnd, radius: 0.1) {
          lerp(start.y, end.y, $0)
        }
      }
  }

  /// Nodes and points on rings around the goal where an enemy fits, is within reach and can
  /// see the goal.
  private func findAttackSpots(
    for goal: SIMD3<Float>, range: Float, height: Float, nodes around: [Int],
    world: CollisionWorld
  ) -> [SIMD3<Float>] {
    let chest = SIMD3<Float>(0, 1.2, 0)
    let flat = SIMD2(goal.x, goal.z)
    var candidates = around.map { position($0) }
    for scale in [Float(0.7), 0.85, 1] {
      for step in 0..<32 {
        let angle = Float(step) / 32 * 2 * .pi
        let point = flat + SIMD2(cos(angle), sin(angle)) * range * scale
        candidates.append(SIMD3(point.x, world.ground(point, feet: goal.y), point.y))
      }
    }
    return candidates.filter { spot in
      let point = SIMD2(spot.x, spot.z)
      return simd_distance(point, flat) <= range && abs(spot.y - goal.y) <= height
        && (openGround[cell(at: point)]
          || spot.y != world.level.terrain.height(x: point.x, z: point.y))
        && colliderGrid.allSatisfy(along: point, point, margin: Self.radius) {
          isClearOf($0, from: point, to: point, radius: Self.radius) { _ in spot.y }
        }
        && world.slabs.isClear(
          point, radius: Self.radius - Self.tolerance, feet: spot.y,
          height: ActorMetrics.enemyHeight)
        && world.isVisible(goal + chest, from: spot + chest)
    }
  }

  /// The height an enemy arrives at walking straight from `start` to `end`, or `nil` if the
  /// ground does not allow it: an edge, or terrain too steep or deep. `heights`, if given,
  /// receives the height at every sample.
  private func walkedHeight(
    from start: SIMD3<Float>, to end: SIMD2<Float>, world: CollisionWorld,
    obstructed: Bool = false, visit: (Float) -> Void = { _ in }
  ) -> Float? {
    let from = SIMD2(start.x, start.z)
    let offset = end - from
    let spacing = world.slabs.prisms.isEmpty ? Self.sampleSpacing : Self.slabSampleSpacing
    let samples = max(Int((simd_length(offset) / spacing).rounded(.up)), 1)
    var height = start.y
    visit(height)
    for sample in 1...samples {
      let point = from + offset * (Float(sample) / Float(samples))
      let terrain = world.level.terrain.height(x: point.x, z: point.y)
      let ground = world.slabs.ground(point, feet: height, above: terrain)
      let rise = abs(ground - height)
      guard rise <= Self.step else { return nil }
      if rise > Self.largestSlopeRise, !world.slabs.prisms.isEmpty {
        let before = from + offset * (Float(sample - 1) / Float(samples))
        guard jump(from: before, at: height, to: point, world: world) <= Self.plannedStep else {
          return nil
        }
      }
      // The end itself may be on ground that no node would be.
      if ground == terrain, sample < samples, !openGround[cell(at: point)] { return nil }
      height = ground
      if obstructed, !world.slabs.prisms.isEmpty,
        !world.slabs.isClear(
          point, radius: Self.radius - Self.tolerance, feet: height,
          height: ActorMetrics.enemyHeight)
      {
        return nil
      }
      visit(height)
    }
    return height
  }

  /// The size of the step in the ground between two close places, found at the edge itself, so
  /// that it does not depend on where the samples fell.
  private func jump(
    from start: SIMD2<Float>, at height: Float, to end: SIMD2<Float>, world: CollisionWorld
  ) -> Float {
    var near = start
    var far = end
    var low = height
    var high = world.ground(end, feet: height)
    for _ in 0..<8 {
      let middle = (near + far) / 2
      let ground = world.ground(middle, feet: low)
      if abs(ground - low) <= abs(high - ground) {
        near = middle
        low = ground
      } else {
        far = middle
        high = ground
      }
    }
    return abs(high - low)
  }

  /// Whether an enemy can walk in a straight line between two places.
  func hasClearLine(
    from start: SIMD3<Float>, to end: SIMD3<Float>, world: CollisionWorld
  ) -> Bool {
    let flatStart = SIMD2(start.x, start.z)
    let flatEnd = SIMD2(end.x, end.z)
    var profile: [Float] = []
    profile.reserveCapacity(Int(simd_distance(flatStart, flatEnd) / Self.slabSampleSpacing) + 2)
    guard
      let arrived = walkedHeight(
        from: start, to: flatEnd, world: world, obstructed: true, visit: { profile.append($0) }),
      abs(arrived - end.y) <= Self.step
    else { return false }
    let last = profile.count - 1
    return colliderGrid.allSatisfy(along: flatStart, flatEnd, margin: Self.radius) {
      isClearOf($0, from: flatStart, to: flatEnd, radius: Self.radius) {
        let along = $0 * Float(last)
        let index = min(max(Int(along), 0), last - 1)
        return lerp(profile[index], profile[index + 1], along - Float(index))
      }
    }
  }

  /// The next node along the path from `node`, or `nil` at its end.
  private func successor(of node: Int) -> Int? {
    var best: Int?
    var bestDistance = distances[node]
    for direction in 0..<8 where links[node] & (1 << direction) != 0 {
      let other = Int(neighbours[node * 8 + direction])
      if distances[other] < bestDistance {
        best = other
        bestDistance = distances[other]
      }
    }
    return best
  }

  /// The point to head for from `position` to reach the goal, or `nil` if no path leads
  /// there. At the end of a path that offers no place to attack from, this is its last node.
  func waypoint(from position: SIMD3<Float>, world: CollisionWorld) -> SIMD2<Float>? {
    let flat = SIMD2(position.x, position.z)
    // Close by: go to the nearest place to attack from. Walking towards it keeps it nearest.
    let close = attackSpots.map { (spot: $0, distance: simd_distance(SIMD2($0.x, $0.z), flat)) }
      .filter {
        $0.distance < 4 * Self.cellSize && abs($0.spot.y - position.y) <= Self.largestRise
      }
      .sorted { $0.distance < $1.distance }
    if let nearest = close.first(where: {
      hasClearLine(from: position, to: $0.spot, world: world)
    }) {
      return SIMD2(nearest.spot.x, nearest.spot.z)
    }

    // Join the path at the best node that can be walked to directly.
    var candidates = nodes(around: position, reach: 1, rise: Self.largestRise)
      .filter { distances[$0] != Self.unreached }
    candidates.sort { (distances[$0], $0) < (distances[$1], $1) }
    var current: Int
    if let visible = candidates.first(where: {
      hasClearLine(from: position, to: self.position($0), world: world)
    }) {
      current = visible
    } else {
      let wider = nodes(around: position, reach: 2, rise: Self.largestRise)
        .filter { distances[$0] != Self.unreached }
      guard
        let nearest = wider.min(by: {
          simd_distance_squared(self.position($0), position)
            < simd_distance_squared(self.position($1), position)
        })
      else { return nil }
      current = nearest
    }
    // Already there: go on to the next one.
    if simd_distance(nodes[current], flat) < 0.1 {
      current = successor(of: current) ?? current
    }
    // Cut the path short where a later node is in a straight line.
    var waypoint = nodes[current]
    for _ in 0..<8 {
      guard let next = successor(of: current),
        hasClearLine(from: position, to: self.position(next), world: world)
      else { break }
      current = next
      waypoint = nodes[current]
    }
    return waypoint
  }
}
