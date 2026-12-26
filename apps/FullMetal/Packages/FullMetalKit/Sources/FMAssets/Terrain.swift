import FMCore
import FMShaderTypes
import simd

/// The island's heights and the meshes drawn from them.
struct Terrain {
  static let cellSize: Float = 1.5
  static let samples = 205
  /// The minimum corner: the grid is centred on the island.
  static let origin = Layout.ringCenter - SIMD2(repeating: Float(samples - 1) * cellSize / 2)

  let heightfield: Heightfield
  private let seed: UInt64

  init(seed: UInt64) {
    self.seed = seed
    var heights: [Float] = []
    heights.reserveCapacity(Self.samples * Self.samples)
    for row in 0..<Self.samples {
      for column in 0..<Self.samples {
        let x = Self.origin.x + Float(column) * Self.cellSize
        let z = Self.origin.y + Float(row) * Self.cellSize
        heights.append(Self.height(x: x, z: z, seed: seed))
      }
    }
    heightfield = Heightfield(
      origin: Self.origin, cellSize: Self.cellSize, columns: Self.samples, rows: Self.samples,
      heights: heights)
  }

  /// Distance from the centre to the waterline in the direction `angle`.
  static func shoreRadius(_ angle: Float, seed: UInt64) -> Float {
    // Noise sampled round a circle, so that the coast closes on itself.
    let around = SIMD2(sin(angle), -cos(angle))
    let broad = around * 6.5 + 20
    let fine = around * 19 + 50
    return Layout.coastRadius + (noise(broad.x, broad.y, seed: seed) - 0.5) * 7
      + (noise(fine.x, fine.y, seed: seed) - 0.5) * 1.6
  }

  private static func height(x: Float, z: Float, seed: UInt64) -> Float {
    let (angle, radius) = Layout.polar(x: x, z: z)
    // Distance inland from the coast; negative at sea.
    let d = shoreRadius(angle, seed: seed) - radius
    if d <= 0 { return max(d * 0.11, -4) }
    let ramp = min(d / 24, 1)
    var height = Layout.floorY * ramp * ramp * (3 - 2 * ramp)
    // Gentle dunes, gone before the flat ground starts.
    let dune = max(0, sin(min(max((d - 3) / 17, 0), 1) * .pi))
    height += dune * (noise(x / 5, z / 5 + 40, seed: seed) - 0.4) * 0.55
    return height
  }

  /// Smooth value noise in 0...1.
  static func noise(_ x: Float, _ y: Float, seed: UInt64) -> Float {
    let cellX = x.rounded(.down)
    let cellY = y.rounded(.down)
    func value(_ dx: Float, _ dy: Float) -> Float {
      let a = UInt64(bitPattern: Int64(cellX + dx))
      let b = UInt64(bitPattern: Int64(cellY + dy))
      var generator = SeededGenerator(
        seed: seed &+ a &* 0x8DA6_B343 &+ b &* 0xD816_3841_F1D3_5A49)
      return generator.nextUnitFloat()
    }
    let fx = x - cellX
    let fy = y - cellY
    let sx = fx * fx * (3 - 2 * fx)
    let sy = fy * fy * (3 - 2 * fy)
    return lerp(lerp(value(0, 0), value(1, 0), sx), lerp(value(0, 1), value(1, 1), sx), sy)
  }

  private func material(x: Float, z: Float, height: Float) -> Material {
    if height < -0.5 { return .seabed }
    let patch = (Self.noise(x / 4, z / 4, seed: seed) - 0.5) * 3
    // Inside the lawn's edge the line is hidden under it, so it can be ragged.
    return Layout.polar(x: x, z: z).radius + patch * 0.4 > 84.2 || height < 1.3 + patch * 0.08
      ? .sand : .grass
  }

  /// Adds the terrain triangles, split by material, to the scene.
  func addMeshes(to scene: inout SceneBuilder) {
    let columns = heightfield.columns
    var normals: [SIMD3<Float>] = []
    normals.reserveCapacity(heightfield.heights.count)
    for row in 0..<heightfield.rows {
      for column in 0..<columns {
        let left = heightfield.position(column: max(column - 1, 0), row: row)
        let right = heightfield.position(column: min(column + 1, columns - 1), row: row)
        let back = heightfield.position(column: column, row: max(row - 1, 0))
        let front = heightfield.position(column: column, row: min(row + 1, heightfield.rows - 1))
        normals.append(
          simd_normalize(
            SIMD3(
              -(right.y - left.y) / (right.x - left.x), 1,
              -(front.y - back.y) / (front.z - back.z))))
      }
    }
    var remap: [[UInt32?]] = Array(
      repeating: Array(repeating: nil, count: heightfield.heights.count),
      count: Material.allCases.count)
    let indices = heightfield.triangleIndices()
    for start in stride(from: 0, to: indices.count, by: 3) {
      let corners = (0..<3).map { Int(indices[start + $0]) }
      let points = corners.map { heightfield.position(column: $0 % columns, row: $0 / columns) }
      let middle = (points[0] + points[1] + points[2]) / 3
      let material = material(x: middle.x, z: middle.z, height: middle.y)
      let added = (0..<3).map { i in
        if let existing = remap[material.rawValue][corners[i]] { return existing }
        let p = points[i]
        let new = scene[material].vertex(p, normals[corners[i]], SIMD2(p.x, p.z) / 4)
        remap[material.rawValue][corners[i]] = new
        return new
      }
      scene[material].face(added[0], added[1], added[2])
    }
  }

  /// Draws the terrain triangles inside a rectangle again, `lift` above the ground.
  /// Edges should lie on grid lines.
  func addOverlay(
    _ material: Material, x: ClosedRange<Float>, z: ClosedRange<Float>, lift: Float,
    to scene: inout SceneBuilder
  ) {
    let indices = heightfield.triangleIndices()
    let columns = heightfield.columns
    for start in stride(from: 0, to: indices.count, by: 3) {
      let points = (0..<3).map { i in
        let index = Int(indices[start + i])
        return heightfield.position(column: index % columns, row: index / columns)
      }
      let middle = (points[0] + points[1] + points[2]) / 3
      guard x.contains(middle.x), z.contains(middle.z) else { continue }
      let up = SIMD3<Float>(0, lift, 0)
      scene[material].triangle(points[0] + up, points[1] + up, points[2] + up, outward: up)
    }
  }
}
