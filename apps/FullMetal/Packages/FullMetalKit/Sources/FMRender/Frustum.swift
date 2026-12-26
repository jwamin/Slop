import simd

/// The volume a camera sees, for skipping what lies wholly outside it.
struct Frustum {
  /// Inward-facing planes: a point is inside when `dot(plane, (point, 1))` is not negative.
  private let planes: [SIMD4<Float>]

  /// Takes the sides and the near side of a reverse-Z projection, which has no far plane.
  init(viewProjection: simd_float4x4) {
    let rows = viewProjection.transpose
    let (x, y, z, w) = (rows.columns.0, rows.columns.1, rows.columns.2, rows.columns.3)
    planes = [w + x, w - x, w + y, w - y, w - z].map { plane in
      let length = simd_length(SIMD3(plane.x, plane.y, plane.z))
      return length > 0 ? plane / length : plane
    }
  }

  func intersects(center: SIMD3<Float>, radius: Float) -> Bool {
    let point = SIMD4(center, 1)
    return planes.allSatisfy { simd_dot($0, point) >= -radius }
  }
}
