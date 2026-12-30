import FMCore
import simd

/// Buckets colliders by the squares of ground their footprints cover, so that a query looks at
/// those nearby instead of all of them.
struct ColliderGrid: Sendable {
  private let cellSize: Float
  private let origin: SIMD2<Float>
  private let columns: Int
  private let rows: Int
  private var cells: [[Int32]]

  init(colliders: [Collider], origin: SIMD2<Float>, size: SIMD2<Float>) {
    let bounds = colliders.map { collider in
      let (center, reach) = Self.footprint(of: collider)
      return (center - reach, center + reach)
    }
    self.init(bounds: bounds, origin: origin, size: size, cellSize: 4)
  }

  /// Buckets anything by the corners of the rectangle it covers.
  init(
    bounds: [(SIMD2<Float>, SIMD2<Float>)], origin: SIMD2<Float>, size: SIMD2<Float>,
    cellSize: Float
  ) {
    self.cellSize = cellSize
    self.origin = origin
    columns = max(Int((size.x / cellSize).rounded(.up)), 1)
    rows = max(Int((size.y / cellSize).rounded(.up)), 1)
    cells = [[Int32]](repeating: [], count: columns * rows)
    for (index, rectangle) in bounds.enumerated() {
      let (low, high) = span(rectangle.0, rectangle.1)
      for row in low.y...high.y {
        for column in low.x...high.x {
          cells[row * columns + column].append(Int32(index))
        }
      }
    }
  }

  /// The collider's bounding circle on the ground.
  static func footprint(of collider: Collider) -> (center: SIMD2<Float>, reach: Float) {
    switch collider.shape {
    case .box(let center, let half, _):
      (SIMD2(center.x, center.z), simd_length(SIMD2(half.x, half.z)))
    case .cylinder(let base, let radius, _):
      (SIMD2(base.x, base.z), radius)
    }
  }

  private func cell(_ point: SIMD2<Float>) -> SIMD2<Int> {
    let scaled = (point - origin) / cellSize
    return SIMD2(
      Int(min(max(scaled.x, 0), Float(columns - 1))), Int(min(max(scaled.y, 0), Float(rows - 1))))
  }

  private func span(_ low: SIMD2<Float>, _ high: SIMD2<Float>) -> (SIMD2<Int>, SIMD2<Int>) {
    (cell(low), cell(high))
  }

  /// Everything that covers the square holding `point`.
  func cellContents(at point: SIMD2<Float>) -> [Int32] {
    let at = cell(point)
    return cells[at.y * columns + at.x]
  }

  /// The colliders that may reach within `margin` of `point`, in their original order.
  func indices(near point: SIMD2<Float>, margin: Float) -> [Int32] {
    let (low, high) = span(point - margin, point + margin)
    var result: [Int32] = []
    for row in low.y...high.y {
      for column in low.x...high.x {
        result += cells[row * columns + column]
      }
    }
    guard low != high else { return result }
    result.sort()
    var count = 0
    for index in result.indices where count == 0 || result[index] != result[count - 1] {
      result[count] = result[index]
      count += 1
    }
    result.removeLast(result.count - count)
    return result
  }

  /// Passes `body` every collider that may come within `margin` of the segment, stopping at the
  /// first it rejects. A collider may be passed more than once.
  func allSatisfy(
    along start: SIMD2<Float>, _ end: SIMD2<Float>, margin: Float, _ body: (Int) -> Bool
  ) -> Bool {
    let along = end - start
    let first = cell(simd_min(start, end) - margin).y
    let last = cell(simd_max(start, end) + margin).y
    for row in first...last {
      // The part of the segment within reach of this row.
      var from: Float = 0
      var to: Float = 1
      if abs(along.y) > 1e-6 {
        // The outer rows also hold whatever lies beyond the grid.
        let low =
          row == 0
          ? -Float.greatestFiniteMagnitude : origin.y + Float(row) * cellSize - margin
        let high =
          row == rows - 1
          ? .greatestFiniteMagnitude : origin.y + Float(row + 1) * cellSize + margin
        let a = (low - start.y) / along.y
        let b = (high - start.y) / along.y
        from = max(from, min(a, b))
        to = min(to, max(a, b))
        if from > to { continue }
      }
      let x0 = start.x + along.x * from
      let x1 = start.x + along.x * to
      let left = cell(SIMD2(min(x0, x1) - margin, 0)).x
      let right = cell(SIMD2(max(x0, x1) + margin, 0)).x
      for column in left...right {
        for index in cells[row * columns + column] where !body(Int(index)) {
          return false
        }
      }
    }
    return true
  }
}
