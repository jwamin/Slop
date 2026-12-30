import simd

/// Returns the linear interpolation from `a` to `b` at `t`.
public func lerp(_ a: Float, _ b: Float, _ t: Float) -> Float {
  a + (b - a) * t
}

/// Returns the linear interpolation from `a` to `b` at `t`.
public func lerp(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
  a + (b - a) * t
}

/// Returns `angle` wrapped to `-pi...pi`.
public func wrapAngle(_ angle: Float) -> Float {
  angle.remainder(dividingBy: 2 * .pi)
}

/// Interpolates between two angles along the shorter way round.
public func lerpAngle(_ a: Float, _ b: Float, _ t: Float) -> Float {
  wrapAngle(a + wrapAngle(b - a) * t)
}

/// Camera and direction maths following `Conventions`.
public enum Look {
  /// Unit vector the camera looks along.
  public static func forward(yaw: Float, pitch: Float) -> SIMD3<Float> {
    SIMD3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
  }

  /// Horizontal unit vector to the right of `yaw`.
  public static func right(yaw: Float) -> SIMD3<Float> {
    SIMD3(cos(yaw), 0, -sin(yaw))
  }

  /// The yaw that faces along the horizontal part of `direction`.
  public static func yaw(facing direction: SIMD3<Float>) -> Float {
    atan2(-direction.x, -direction.z)
  }

  /// Applies a look delta `(yaw, pitch)`, wrapping yaw and clamping pitch.
  ///
  /// The simulation and the render-rate camera both use this, so they agree.
  public static func applying(
    _ delta: SIMD2<Float>, yaw: Float, pitch: Float
  ) -> (yaw: Float, pitch: Float) {
    let limit = Conventions.maximumPitch
    return (wrapAngle(yaw + delta.x), min(max(pitch + delta.y, -limit), limit))
  }
}

extension simd_float4x4 {
  /// A translation matrix.
  public init(translation t: SIMD3<Float>) {
    self = matrix_identity_float4x4
    columns.3 = SIMD4(t, 1)
  }

  /// A rotation about +y.
  public init(yaw: Float) {
    self.init(simd_quatf(angle: yaw, axis: SIMD3(0, 1, 0)))
  }

  /// A rotation about +x.
  public init(pitch: Float) {
    self.init(simd_quatf(angle: pitch, axis: SIMD3(1, 0, 0)))
  }

  /// A scaling matrix.
  public init(scale s: SIMD3<Float>) {
    self.init(diagonal: SIMD4(s, 1))
  }

  /// The sub-pixel jitter to multiply onto a view-projection matrix:
  /// `jittered = projectionJitter(...) * viewProjection`.
  ///
  /// - Parameters:
  ///   - pixels: `FMFrameUniforms.jitter`: the sample point's offset from the pixel centre,
  ///     x right and y down. The image moves the opposite way.
  ///   - renderSize: Render target size in pixels.
  public static func projectionJitter(
    pixels: SIMD2<Float>, renderSize: SIMD2<Float>
  ) -> simd_float4x4 {
    simd_float4x4(
      translation: SIMD3(-2 * pixels.x / renderSize.x, 2 * pixels.y / renderSize.y, 0))
  }

  /// A right-handed perspective projection with reverse-Z and an infinite far plane.
  ///
  /// - Parameters:
  ///   - verticalFieldOfView: Full vertical angle in radians.
  ///   - aspectRatio: Width divided by height.
  ///   - near: Distance to the near plane, which maps to depth 1.
  public static func reverseZPerspective(
    verticalFieldOfView: Float, aspectRatio: Float, near: Float
  ) -> simd_float4x4 {
    let f = 1 / tan(verticalFieldOfView / 2)
    return simd_float4x4(
      columns: (
        SIMD4(f / aspectRatio, 0, 0, 0),
        SIMD4(0, f, 0, 0),
        SIMD4(0, 0, 0, -1),
        SIMD4(0, 0, near, 0)
      )
    )
  }
}
