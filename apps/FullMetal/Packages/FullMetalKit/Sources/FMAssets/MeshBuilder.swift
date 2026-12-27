import FMCore
import FMShaderTypes
import simd

/// Accumulates one indexed triangle list.
///
/// Every face takes an `outward` hint and orders its corners counter-clockwise around it, so
/// winding and normals cannot disagree.
struct MeshBuilder {
  private(set) var vertices: [FMVertex] = []
  private(set) var indices: [UInt32] = []

  var isEmpty: Bool { indices.isEmpty }
  var triangleCount: Int { indices.count / 3 }
  var mesh: MeshData { MeshData(vertices: vertices, indices: indices) }

  /// The triangles grouped by the square of ground, `size` across, under their middles. The
  /// order of the groups is fixed.
  func split(into size: Float) -> [MeshData] {
    var groups: [SIMD2<Int32>: [UInt32]] = [:]
    for start in stride(from: 0, to: indices.count, by: 3) {
      let corners = indices[start..<start + 3]
      let middle = corners.reduce(SIMD3<Float>.zero) { $0 + vertices[Int($1)].position } / 3
      let key = SIMD2(
        Int32((middle.x / size).rounded(.down)), Int32((middle.z / size).rounded(.down)))
      groups[key, default: []] += corners
    }
    var remap = [UInt32](repeating: .max, count: vertices.count)
    return groups.keys.sorted { ($0.y, $0.x) < ($1.y, $1.x) }.map { key in
      var part = MeshData(vertices: [], indices: [])
      var used: [Int] = []
      for index in groups[key, default: []] {
        if remap[Int(index)] == .max {
          remap[Int(index)] = UInt32(part.vertices.count)
          part.vertices.append(vertices[Int(index)])
          used.append(Int(index))
        }
        part.indices.append(remap[Int(index)])
      }
      for index in used { remap[index] = .max }
      return part
    }
  }

  mutating func vertex(_ position: SIMD3<Float>, _ normal: SIMD3<Float>, _ uv: SIMD2<Float>)
    -> UInt32
  {
    vertices.append(FMVertex(position: position, normal: simd_normalize(normal), uv: uv))
    return UInt32(vertices.count - 1)
  }

  /// Adds a triangle between existing vertices, flipping it to agree with their normals.
  /// Slivers with no area are dropped.
  mutating func face(_ a: UInt32, _ b: UInt32, _ c: UInt32) {
    let va = vertices[Int(a)]
    let vb = vertices[Int(b)]
    let vc = vertices[Int(c)]
    let cross = simd_cross(vb.position - va.position, vc.position - va.position)
    guard simd_length_squared(cross) > 1e-12 else { return }
    if simd_dot(cross, va.normal + vb.normal + vc.normal) >= 0 {
      indices += [a, b, c]
    } else {
      indices += [a, c, b]
    }
  }

  /// A flat triangle facing `outward`.
  mutating func triangle(
    _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, outward: SIMD3<Float>
  ) {
    var normal = simd_cross(b - a, c - a)
    guard simd_length_squared(normal) > 1e-12 else { return }
    if simd_dot(normal, outward) < 0 { normal = -normal }
    let i = vertex(a, normal, planarUV(a, normal))
    let j = vertex(b, normal, planarUV(b, normal))
    let k = vertex(c, normal, planarUV(c, normal))
    face(i, j, k)
  }

  /// A quad with corners in order round its edge, flat unless `normals` are given.
  mutating func quad(
    _ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>,
    outward: SIMD3<Float>, normals: [SIMD3<Float>]? = nil
  ) {
    let corners = [a, b, c, d]
    var flat = simd_cross(c - a, d - b)
    guard simd_length_squared(flat) > 1e-12 else { return }
    if simd_dot(flat, outward) < 0 { flat = -flat }
    let added = (0..<4).map { index in
      vertex(corners[index], normals?[index] ?? flat, planarUV(corners[index], flat))
    }
    face(added[0], added[1], added[2])
    face(added[0], added[2], added[3])
  }

  private func planarUV(_ p: SIMD3<Float>, _ normal: SIMD3<Float>) -> SIMD2<Float> {
    let n = simd_abs(normal)
    if n.y >= n.x && n.y >= n.z { return SIMD2(p.x, p.z) }
    return n.x >= n.z ? SIMD2(p.z, -p.y) : SIMD2(p.x, -p.y)
  }

  /// A box with bevelled edges; `bevel` 0 gives a plain box.
  mutating func box(
    center: SIMD3<Float>, half: SIMD3<Float>, bevel: Float = 0, rotation: simd_quatf = .identity
  ) {
    let b = min(bevel, half.min() * 0.9)
    func place(_ p: SIMD3<Float>) -> SIMD3<Float> { center + rotation.act(p) }
    func axis(_ i: Int, _ sign: Float) -> SIMD3<Float> {
      var v = SIMD3<Float>.zero
      v[i] = sign
      return v
    }
    // The corner of the face on `a`, towards the given signs on the other two axes.
    func corner(_ a: Int, _ sa: Float, _ u: Int, _ su: Float, _ v: Int, _ sv: Float)
      -> SIMD3<Float>
    {
      var p = SIMD3<Float>.zero
      p[a] = sa * half[a]
      p[u] = su * (half[u] - b)
      p[v] = sv * (half[v] - b)
      return place(p)
    }
    let signs: [Float] = [-1, 1]
    for a in 0..<3 {
      let u = (a + 1) % 3
      let v = (a + 2) % 3
      for s in signs {
        quad(
          corner(a, s, u, -1, v, -1), corner(a, s, u, 1, v, -1),
          corner(a, s, u, 1, v, 1), corner(a, s, u, -1, v, 1),
          outward: rotation.act(axis(a, s)))
      }
    }
    guard b > 0 else { return }
    for a in 0..<3 {
      let u = (a + 1) % 3
      let v = (a + 2) % 3
      // Edges parallel to `v`, joining the faces on `a` and `u`.
      for sa in signs {
        for su in signs {
          quad(
            corner(a, sa, u, su, v, -1), corner(a, sa, u, su, v, 1),
            corner(u, su, a, sa, v, 1), corner(u, su, a, sa, v, -1),
            outward: rotation.act(axis(a, sa) + axis(u, su)))
        }
      }
    }
    for x in signs {
      for y in signs {
        for z in signs {
          triangle(
            corner(0, x, 1, y, 2, z), corner(1, y, 0, x, 2, z), corner(2, z, 0, x, 1, y),
            outward: rotation.act(SIMD3(x, y, z)))
        }
      }
    }
  }

  /// The solid of a `Slab`: a planar quad and the same one `thickness` below, with sides.
  mutating func prism(top: [SIMD3<Float>], thickness: Float) {
    let down = SIMD3<Float>(0, -thickness, 0)
    let middle = top.reduce(SIMD3<Float>.zero, +) / 4
    quad(top[0], top[1], top[2], top[3], outward: SIMD3(0, 1, 0))
    quad(
      top[0] + down, top[1] + down, top[2] + down, top[3] + down, outward: SIMD3(0, -1, 0))
    for i in 0..<4 {
      let a = top[i]
      let b = top[(i + 1) % 4]
      var outward = (a + b) / 2 - middle
      outward.y = 0
      quad(a, b, b + down, a + down, outward: outward)
    }
  }

  /// A smooth, optionally tapered tube from `start` to `end`, with flat end caps.
  mutating func tube(
    from start: SIMD3<Float>, to end: SIMD3<Float>, radius: Float, endRadius: Float? = nil,
    sides: Int = 8, caps: Bool = true
  ) {
    let top = endRadius ?? radius
    let length = simd_length(end - start)
    let axis = (end - start) / length
    let helper: SIMD3<Float> = abs(axis.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
    let side = simd_normalize(simd_cross(axis, helper))
    let other = simd_cross(axis, side)
    let slope = (radius - top) / length
    func radial(_ i: Int) -> SIMD3<Float> {
      let angle = Float(i) / Float(sides) * 2 * .pi
      return side * cos(angle) + other * sin(angle)
    }
    var lower: [UInt32] = []
    var upper: [UInt32] = []
    for i in 0...sides {
      let r = radial(i % sides)
      let u = Float(i) / Float(sides)
      lower.append(vertex(start + r * radius, r + axis * slope, SIMD2(u, 0)))
      upper.append(vertex(end + r * top, r + axis * slope, SIMD2(u, length)))
    }
    for i in 0..<sides {
      face(lower[i], lower[i + 1], upper[i + 1])
      face(lower[i], upper[i + 1], upper[i])
    }
    guard caps else { return }
    for i in 0..<sides {
      let a = radial(i)
      let b = radial((i + 1) % sides)
      triangle(start, start + a * radius, start + b * radius, outward: -axis)
      triangle(end, end + a * top, end + b * top, outward: axis)
    }
  }

  /// A smooth ellipsoid.
  mutating func ellipsoid(
    center: SIMD3<Float>, radii: SIMD3<Float>, sides: Int = 12, stacks: Int = 8,
    rotation: simd_quatf = .identity
  ) {
    var rings: [[UInt32]] = []
    for stack in 0...stacks {
      let polar = Float(stack) / Float(stacks) * .pi
      let ringSine = stack == 0 || stack == stacks ? 0 : sin(polar)
      rings.append(
        (0...sides).map { i in
          let angle = Float(i % sides) / Float(sides) * 2 * .pi
          let unit = SIMD3(ringSine * cos(angle), -cos(polar), ringSine * sin(angle))
          return vertex(
            center + rotation.act(unit * radii), rotation.act(unit / radii),
            SIMD2(Float(i) / Float(sides), Float(stack) / Float(stacks)))
        })
    }
    for stack in 0..<stacks {
      for i in 0..<sides {
        face(rings[stack][i], rings[stack][i + 1], rings[stack + 1][i + 1])
        face(rings[stack][i], rings[stack + 1][i + 1], rings[stack + 1][i])
      }
    }
  }

  /// A faceted boulder: a coarse ellipsoid with its points pushed in and out.
  mutating func boulder(radii: SIMD3<Float>, generator: inout SeededGenerator) {
    let sides = 9
    let stacks = 6
    var rings: [[SIMD3<Float>]] = []
    for stack in 0...stacks {
      let polar = Float(stack) / Float(stacks) * .pi
      let pole = stack == 0 || stack == stacks
      var ring: [SIMD3<Float>] = []
      for i in 0..<sides {
        let angle = (Float(i) + Float(stack % 2) * 0.5) / Float(sides) * 2 * .pi
        let unit = SIMD3(sin(polar) * cos(angle), -cos(polar), sin(polar) * sin(angle))
        let scale = generator.float(in: 0.75...1.15)
        ring.append(pole ? SIMD3(0, -cos(polar) * radii.y, 0) : unit * radii * scale)
      }
      rings.append(ring)
    }
    for stack in 0..<stacks {
      for i in 0..<sides {
        let j = (i + 1) % sides
        let a = rings[stack][i]
        let b = rings[stack][j]
        let c = rings[stack + 1][j]
        let d = rings[stack + 1][i]
        triangle(a, b, c, outward: a + b + c)
        triangle(a, c, d, outward: a + c + d)
      }
    }
  }

  /// A ring of circular cross-section about the local +y axis.
  mutating func torus(
    center: SIMD3<Float>, radius: Float, thickness: Float, rotation: simd_quatf = .identity,
    segments: Int = 32, sides: Int = 8
  ) {
    var rings: [[UInt32]] = []
    for s in 0...segments {
      let angle = Float(s % segments) / Float(segments) * 2 * .pi
      let out = SIMD3(cos(angle), 0, sin(angle))
      rings.append(
        (0...sides).map { i in
          let turn = Float(i % sides) / Float(sides) * 2 * .pi
          let normal = out * cos(turn) + SIMD3(0, sin(turn), 0)
          return vertex(
            center + rotation.act(out * radius + normal * thickness), rotation.act(normal),
            SIMD2(Float(s), Float(i) / Float(sides)))
        })
    }
    for s in 0..<segments {
      for i in 0..<sides {
        face(rings[s][i], rings[s + 1][i], rings[s + 1][i + 1])
        face(rings[s][i], rings[s + 1][i + 1], rings[s][i + 1])
      }
    }
  }
}

extension simd_quatf {
  static var identity: simd_quatf { simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }

  static func yaw(_ angle: Float) -> simd_quatf {
    simd_quatf(angle: angle, axis: SIMD3(0, 1, 0))
  }

  static func pitch(_ angle: Float) -> simd_quatf {
    simd_quatf(angle: angle, axis: SIMD3(1, 0, 0))
  }

  static func roll(_ angle: Float) -> simd_quatf {
    simd_quatf(angle: angle, axis: SIMD3(0, 0, 1))
  }
}
