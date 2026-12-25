import FMCore
import FMShaderTypes
import simd

/// The island's heights and the meshes drawn from them.
struct Terrain {
  static let cellSize: Float = 1.5
  static let samples = 129
  static let origin = SIMD2<Float>(-96, -96)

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

  /// z of the waterline on the northern beach.
  static func shoreZ(x: Float, seed: UInt64) -> Float {
    -52 + (noise(x / 17, 0.5, seed: seed) - 0.5) * 7 + (noise(x / 6, 3.5, seed: seed) - 0.5) * 1.6
  }

  /// Distance inland from the coast; negative at sea.
  private static func inland(x: Float, z: Float, seed: UInt64) -> Float {
    let wobble = (noise(x / 13 + 20, z / 13, seed: seed) - 0.5) * 7
    let north = z - shoreZ(x: x, seed: seed)
    // A rounded box keeps the other three coasts from meeting in hard corners.
    let corner: Float = 24
    let q = SIMD2(abs(x) - (76 - corner), z - (80 - corner))
    let outside = simd_length(simd_max(q, .zero)) + min(max(q.x, q.y), 0) - corner
    return min(north, wobble - outside)
  }

  private static func height(x: Float, z: Float, seed: UInt64) -> Float {
    let d = inland(x: x, z: z, seed: seed)
    if d <= 0 { return max(d * 0.11, -4) }
    let ramp = min(d / 24, 1)
    var height = Layout.floorY * ramp * ramp * (3 - 2 * ramp)
    // Gentle dunes, gone before the flat ground starts.
    let dune = max(0, sin(min(max((d - 3) / 17, 0), 1) * .pi))
    height += dune * (noise(x / 5, z / 5 + 40, seed: seed) - 0.4) * 0.55
    // A low wooded ridge behind the courtyard closes the view to the south.
    let rise = max(0, 1 - abs(z - 63) / 13)
    let crest = 4.5 + (noise(x / 11, 7.5, seed: seed) - 0.5) * 3
    let ends = min(max((62 - abs(x)) / 16, 0), 1)
    height += crest * rise * rise * (3 - 2 * rise) * ends * ramp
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
    return z + patch < -27 || height < 1.3 + patch * 0.08 ? .sand : .grass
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
