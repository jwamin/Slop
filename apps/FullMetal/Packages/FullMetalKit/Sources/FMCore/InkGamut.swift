import Foundation
import simd

/// The colours that process inks can show on an sRGB screen, and the way back into them.
///
/// A colour inside the range is left as it is. One outside becomes the nearest colour on the
/// edge of the range with the same hue, so it keeps as much of its colour as the inks allow.
///
/// Building one takes a few thousand colour conversions, so keep it.
public struct InkGamut: Sendable {
  /// A segment of the edge of the range in one hue's plane, as `(lightness, chroma)`.
  private struct Edge {
    var from: SIMD2<Float>
    var to: SIMD2<Float>
  }

  private static let hueCount = 180
  /// Steps along each side of each face of the range.
  private static let faceSteps = 16
  /// What a change of lightness costs against the same change of chroma. Below 1, a colour
  /// gives up lightness to stay colourful.
  private static let lightnessWeight: Float = 0.6

  /// The edge of the range in each hue's plane.
  private var planes = [[Edge]](repeating: [], count: hueCount)

  public init() {
    for triangle in Self.boundary() {
      add(triangle)
    }
  }

  /// `srgb` (transfer curve applied, 0...1) unchanged if the inks can show it, or else the
  /// nearest colour of the same hue that they can.
  public func mapped(_ srgb: SIMD3<Float>) -> SIMD3<Float> {
    let lab = Self.oklab(Self.linear(srgb))
    let chroma = simd_length(SIMD2(lab.y, lab.z))
    // Every grey from black to white is within the range.
    guard chroma > 2e-3 else { return srgb }
    let turn = atan2(lab.z, lab.y) / (2 * .pi) * Float(Self.hueCount)
    let wrapped = turn < 0 ? turn + Float(Self.hueCount) : turn
    let low = Int(wrapped) % Self.hueCount
    // Blended between the two nearest planes, so that the edge has no steps.
    let blend = wrapped - wrapped.rounded(.down)
    let point = SIMD2(lab.x, chroma)
    let first = nearest(to: point, in: planes[low])
    let second = nearest(to: point, in: planes[(low + 1) % Self.hueCount])
    let result = first + (second - first) * blend
    guard result != point else { return srgb }
    let scale = result.y / chroma
    let linear = Self.linearSRGB(SIMD3(result.x, lab.y * scale, lab.z * scale))
    return Self.encoded(simd_clamp(linear, .zero, .one))
  }

  /// `point` if it is inside this hue's plane of the range, or else the nearest point of its
  /// edge.
  private func nearest(to point: SIMD2<Float>, in edges: [Edge]) -> SIMD2<Float> {
    let weight = SIMD2<Float>(Self.lightnessWeight, 1)
    var best = point
    var bestDistance = Float.infinity
    for edge in edges {
      // Inside if the edge is crossed at this lightness farther from grey than the point.
      let rise = edge.to.x - edge.from.x
      if rise != 0 {
        let u = (point.x - edge.from.x) / rise
        if u >= 0, u <= 1, edge.from.y + (edge.to.y - edge.from.y) * u >= point.y {
          return point
        }
      }
      let start = edge.from * weight
      let along = edge.to * weight - start
      let offset = point * weight - start
      let t = simd_clamp(simd_dot(offset, along) / max(simd_length_squared(along), 1e-12), 0, 1)
      let distance = simd_length_squared(offset - along * t)
      if distance < bestDistance {
        bestDistance = distance
        best = edge.from + (edge.to - edge.from) * t
      }
    }
    return best
  }

  /// Cuts a triangle of the boundary by the plane of each hue it spans.
  private mutating func add(_ triangle: [SIMD3<Float>]) {
    for index in 0..<Self.hueCount {
      let angle = Float(index) / Float(Self.hueCount) * 2 * .pi
      let out = SIMD2(cos(angle), sin(angle))
      // Each corner as (lightness, chroma along this hue) and its distance from the plane.
      var points: [SIMD2<Float>] = []
      for side in 0..<3 {
        let a = triangle[side]
        let b = triangle[(side + 1) % 3]
        let first = a.z * out.x - a.y * out.y
        let second = b.z * out.x - b.y * out.y
        guard (first < 0) != (second < 0) else { continue }
        let p = a + (b - a) * (first / (first - second))
        points.append(SIMD2(p.x, p.y * out.x + p.z * out.y))
      }
      guard points.count == 2, max(points[0].y, points[1].y) > 0 else { continue }
      // Cut off what lies beyond the grey axis, in the opposite hue.
      for end in 0..<2 where points[end].y < 0 {
        let other = points[1 - end]
        points[end] = other + (points[end] - other) * (other.y / (other.y - points[end].y))
      }
      planes[index].append(Edge(from: points[0], to: points[1]))
    }
  }

  /// Triangles covering the outside of the range, in OKLab.
  ///
  /// Black ink extends the cube of the three colour inks along one direction. The outline of
  /// that has twelve faces: the three meeting at paper white, the three meeting at solid black
  /// with black ink, and six on which the amount of black ink varies.
  private static func boundary() -> [[SIMD3<Float>]] {
    var faces: [(Float, Float) -> InkColor] = []
    func ink(_ values: [Float]) -> InkColor {
      InkColor(c: values[0], m: values[1], y: values[2], k: values[3])
    }
    for fixed in 0..<3 {
      let free = [0, 1, 2].filter { $0 != fixed }
      for (held, black) in [(Float(0), Float(0)), (100, 100)] {
        faces.append { s, t in
          var values: [Float] = [0, 0, 0, black]
          values[fixed] = held
          values[free[0]] = s
          values[free[1]] = t
          return ink(values)
        }
      }
      for (first, second) in [(free[0], free[1]), (free[1], free[0])] {
        faces.append { s, t in
          var values: [Float] = [0, 0, 0, t]
          values[first] = 100
          values[second] = 0
          values[fixed] = s
          return ink(values)
        }
      }
    }
    var triangles: [[SIMD3<Float>]] = []
    let steps = faceSteps
    for face in faces {
      let points = (0...steps).map { row in
        (0...steps).map { column in
          let color = face(
            Float(column) / Float(steps) * 100, Float(row) / Float(steps) * 100)
          return oklab(color.linear)
        }
      }
      for row in 0..<steps {
        for column in 0..<steps {
          let a = points[row][column]
          let b = points[row][column + 1]
          let c = points[row + 1][column + 1]
          let d = points[row + 1][column]
          triangles.append([a, b, c])
          triangles.append([a, c, d])
        }
      }
    }
    return triangles
  }

  // MARK: - Colour spaces

  /// sRGB's transfer curve, removed.
  public static func linear(_ srgb: SIMD3<Float>) -> SIMD3<Float> {
    func one(_ value: Float) -> Float {
      value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return SIMD3(one(srgb.x), one(srgb.y), one(srgb.z))
  }

  /// sRGB's transfer curve, applied.
  public static func encoded(_ linear: SIMD3<Float>) -> SIMD3<Float> {
    func one(_ value: Float) -> Float {
      value <= 0.003_130_8 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }
    return SIMD3(one(linear.x), one(linear.y), one(linear.z))
  }

  /// Björn Ottosson's OKLab, in which equal steps look about equal.
  public static func oklab(_ linear: SIMD3<Float>) -> SIMD3<Float> {
    let l = cbrt(simd_dot(linear, SIMD3(0.412_221_47, 0.536_332_54, 0.051_445_99)))
    let m = cbrt(simd_dot(linear, SIMD3(0.211_903_50, 0.680_699_55, 0.107_396_96)))
    let s = cbrt(simd_dot(linear, SIMD3(0.088_302_46, 0.281_718_84, 0.629_978_70)))
    let lms = SIMD3(l, m, s)
    return SIMD3(
      simd_dot(lms, SIMD3(0.210_454_26, 0.793_617_78, -0.004_072_05)),
      simd_dot(lms, SIMD3(1.977_998_50, -2.428_592_21, 0.450_593_71)),
      simd_dot(lms, SIMD3(0.025_904_04, 0.782_771_77, -0.808_675_77)))
  }

  private static func linearSRGB(_ lab: SIMD3<Float>) -> SIMD3<Float> {
    let l = lab.x + 0.396_337_78 * lab.y + 0.215_803_76 * lab.z
    let m = lab.x - 0.105_561_35 * lab.y - 0.063_854_17 * lab.z
    let s = lab.x - 0.089_484_18 * lab.y - 1.291_485_55 * lab.z
    let lms = SIMD3(l * l * l, m * m * m, s * s * s)
    return SIMD3(
      simd_dot(lms, SIMD3(4.076_741_66, -3.307_711_59, 0.230_969_93)),
      simd_dot(lms, SIMD3(-1.268_438_00, 2.609_757_40, -0.341_319_40)),
      simd_dot(lms, SIMD3(-0.004_196_09, -0.703_418_61, 1.707_614_70)))
  }
}
