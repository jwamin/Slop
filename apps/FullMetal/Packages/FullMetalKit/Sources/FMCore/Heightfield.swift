import simd

/// Terrain heights on a regular grid.
///
/// Each cell is split along the diagonal from `(column + 1, row)` to `(column, row + 1)`.
/// `height(x:z:)` follows exactly the triangles of `triangleIndices()`, so a mesh built with
/// those indices matches what the simulation walks on.
public struct Heightfield: Sendable, Equatable {
  /// World `(x, z)` of sample `(0, 0)`, the minimum corner.
  public let origin: SIMD2<Float>
  /// Distance between neighbouring samples.
  public let cellSize: Float
  /// Number of samples along +x.
  public let columns: Int
  /// Number of samples along +z.
  public let rows: Int
  /// World y of each sample: `heights[row * columns + column]`.
  public let heights: [Float]

  /// Creates a heightfield. Needs at least 2 × 2 samples and `columns * rows` heights.
  public init(origin: SIMD2<Float>, cellSize: Float, columns: Int, rows: Int, heights: [Float]) {
    precondition(columns >= 2 && rows >= 2 && heights.count == columns * rows && cellSize > 0)
    self.origin = origin
    self.cellSize = cellSize
    self.columns = columns
    self.rows = rows
    self.heights = heights
  }

  /// The maximum `(x, z)` corner.
  public var maximum: SIMD2<Float> {
    origin + SIMD2(Float(columns - 1), Float(rows - 1)) * cellSize
  }

  /// World position of a sample.
  public func position(column: Int, row: Int) -> SIMD3<Float> {
    SIMD3(
      origin.x + Float(column) * cellSize,
      heights[row * columns + column],
      origin.y + Float(row) * cellSize
    )
  }

  /// Ground height at `(x, z)`. Points outside the grid take the height of the nearest edge.
  public func height(x: Float, z: Float) -> Float {
    let u = min(max((x - origin.x) / cellSize, 0), Float(columns - 1))
    let v = min(max((z - origin.y) / cellSize, 0), Float(rows - 1))
    let column = min(Int(u), columns - 2)
    let row = min(Int(v), rows - 2)
    let fu = u - Float(column)
    let fv = v - Float(row)
    let index = row * columns + column
    let h00 = heights[index]
    let h10 = heights[index + 1]
    let h01 = heights[index + columns]
    let h11 = heights[index + columns + 1]
    if fu + fv <= 1 {
      return h00 + (h10 - h00) * fu + (h01 - h00) * fv
    }
    return h11 + (h01 - h11) * (1 - fu) + (h10 - h11) * (1 - fv)
  }

  /// Unit upward normal of the triangle under `(x, z)`; points outside use the nearest edge.
  public func normal(x: Float, z: Float) -> SIMD3<Float> {
    let u = min(max((x - origin.x) / cellSize, 0), Float(columns - 1))
    let v = min(max((z - origin.y) / cellSize, 0), Float(rows - 1))
    let column = min(Int(u), columns - 2)
    let row = min(Int(v), rows - 2)
    let upper = u - Float(column) + v - Float(row) > 1
    let p10 = position(column: column + 1, row: row)
    let p01 = position(column: column, row: row + 1)
    let corner = position(column: column + (upper ? 1 : 0), row: row + (upper ? 1 : 0))
    // Edge order is reversed in the upper triangle to keep the normal pointing up.
    let first = upper ? p10 - corner : p01 - corner
    let second = upper ? p01 - corner : p10 - corner
    return simd_normalize(simd_cross(first, second))
  }

  /// Counter-clockwise (seen from above) triangle indices into `heights`.
  public func triangleIndices() -> [UInt32] {
    var indices: [UInt32] = []
    indices.reserveCapacity((columns - 1) * (rows - 1) * 6)
    for row in 0..<(rows - 1) {
      for column in 0..<(columns - 1) {
        let i00 = UInt32(row * columns + column)
        let i10 = i00 + 1
        let i01 = i00 + UInt32(columns)
        let i11 = i01 + 1
        indices += [i00, i01, i10, i10, i01, i11]
      }
    }
    return indices
  }
}
