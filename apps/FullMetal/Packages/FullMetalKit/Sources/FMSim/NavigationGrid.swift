import FMCore
import simd

/// A walkability grid and a distance field towards one goal, so enemies find doorways.
struct NavigationGrid: Sendable {
  private static let cellSize: Float = 0.5
  /// Less than the enemy radius, so that every legal doorway keeps a walkable line. The
  /// collision response keeps enemies at their full radius.
  private static let clearance: Float = 0.35
  private static let unreached = Int32.max

  private let origin: SIMD2<Float>
  private let columns: Int
  private let rows: Int
  private let walkable: [Bool]
  private var distances: [Int32]
  private(set) var goalCell: Int?

  init(world: CollisionWorld) {
    let terrain = world.level.terrain
    let size = terrain.maximum - terrain.origin
    origin = terrain.origin
    columns = max(Int((size.x / Self.cellSize).rounded(.up)), 1)
    rows = max(Int((size.y / Self.cellSize).rounded(.up)), 1)
    var open = [Bool](repeating: true, count: columns * rows)
    for row in 0..<rows {
      for column in 0..<columns {
        let point = origin + (SIMD2(Float(column), Float(row)) + 0.5) * Self.cellSize
        let height = terrain.height(x: point.x, z: point.y)
        if world.isSteep(point) || world.isTooDeep(height: height) {
          open[row * columns + column] = false
        }
      }
    }
    for collider in world.level.colliders {
      let (center, reach) = Self.footprint(of: collider)
      let low = (center - reach - Self.clearance - origin) / Self.cellSize
      let high = (center + reach + Self.clearance - origin) / Self.cellSize
      let firstColumn = max(Int(low.x), 0)
      let lastColumn = min(Int(high.x), columns - 1)
      let firstRow = max(Int(low.y), 0)
      let lastRow = min(Int(high.y), rows - 1)
      guard firstColumn <= lastColumn, firstRow <= lastRow else { continue }
      for row in firstRow...lastRow {
        for column in firstColumn...lastColumn {
          let point = origin + (SIMD2(Float(column), Float(row)) + 0.5) * Self.cellSize
          let feet = terrain.height(x: point.x, z: point.y)
          if CollisionWorld.blocks(collider, feet: feet, height: ActorMetrics.enemyHeight),
            CollisionWorld.separation(of: point, radius: Self.clearance, from: collider) != nil
          {
            open[row * columns + column] = false
          }
        }
      }
    }
    walkable = open
    distances = [Int32](repeating: Self.unreached, count: columns * rows)
  }

  private static func footprint(of collider: Collider) -> (center: SIMD2<Float>, reach: Float) {
    switch collider.shape {
    case .box(let center, let half, _):
      (SIMD2(center.x, center.z), simd_length(SIMD2(half.x, half.z)))
    case .cylinder(let base, let radius, _):
      (SIMD2(base.x, base.z), radius)
    }
  }

  func cell(at point: SIMD2<Float>) -> Int {
    let scaled = (point - origin) / Self.cellSize
    let column = min(max(Int(scaled.x), 0), columns - 1)
    let row = min(max(Int(scaled.y), 0), rows - 1)
    return row * columns + column
  }

  private func center(of cell: Int) -> SIMD2<Float> {
    origin + (SIMD2(Float(cell % columns), Float(cell / columns)) + 0.5) * Self.cellSize
  }

  /// Recomputes the distance field towards `goal`.
  mutating func setGoal(_ goal: SIMD2<Float>) {
    let target = cell(at: goal)
    goalCell = target
    for index in distances.indices { distances[index] = Self.unreached }
    // The goal's own cell may be blocked when the goal stands against a wall.
    var queue = walkable[target] ? [target] : neighbours(of: target).filter { walkable[$0] }
    for start in queue { distances[start] = 0 }
    var head = 0
    while head < queue.count {
      let current = queue[head]
      head += 1
      let column = current % columns
      let next = distances[current] + 1
      func visit(_ other: Int) {
        if walkable[other], distances[other] == Self.unreached {
          distances[other] = next
          queue.append(other)
        }
      }
      if column > 0 { visit(current - 1) }
      if column < columns - 1 { visit(current + 1) }
      if current >= columns { visit(current - columns) }
      if current < columns * (rows - 1) { visit(current + columns) }
    }
  }

  private func neighbours(of cell: Int) -> [Int] {
    let column = cell % columns
    let row = cell / columns
    var result: [Int] = []
    for dRow in -1...1 {
      for dColumn in -1...1 where dRow != 0 || dColumn != 0 {
        let c = column + dColumn
        let r = row + dRow
        if c >= 0, c < columns, r >= 0, r < rows { result.append(r * columns + c) }
      }
    }
    return result
  }

  /// Whether the straight line between two points stays on walkable cells.
  func hasClearLine(from start: SIMD2<Float>, to end: SIMD2<Float>) -> Bool {
    let offset = end - start
    let samples = Int((simd_length(offset) / (Self.cellSize * 0.5)).rounded(.up))
    guard samples > 1 else { return true }
    return (1..<samples).allSatisfy { sample in
      walkable[cell(at: start + offset * (Float(sample) / Float(samples)))]
    }
  }

  /// The point to head for from `position` to reach the goal, or `nil` if there is no path.
  func waypoint(from position: SIMD2<Float>) -> SIMD2<Float>? {
    var current = cell(at: position)
    var waypoint: SIMD2<Float>?
    // Look a few cells ahead and take the furthest one in a straight line.
    for _ in 0..<8 {
      var best = current
      var bestDistance = distances[current]
      let column = current % columns
      for other in neighbours(of: current) where distances[other] < bestDistance {
        // No diagonal steps past a blocked corner.
        let dColumn = other % columns - column
        let dRow = other / columns - current / columns
        if dColumn != 0, dRow != 0,
          !walkable[current + dColumn] || !walkable[current + dRow * columns]
        {
          continue
        }
        best = other
        bestDistance = distances[other]
      }
      if best == current { break }
      current = best
      let point = center(of: current)
      if waypoint != nil, !hasClearLine(from: position, to: point) { break }
      waypoint = point
    }
    return waypoint
  }
}
