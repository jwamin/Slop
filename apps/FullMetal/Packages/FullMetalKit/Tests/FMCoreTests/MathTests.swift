import FMCore
import Testing
import simd

private func isClose(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Bool {
  simd_distance(a, b) < 1e-5
}

struct MathTests {
  @Test func reverseZMapsNearToOneAndFarTowardsZero() {
    let projection = simd_float4x4.reverseZPerspective(
      verticalFieldOfView: .pi / 2, aspectRatio: 2, near: 0.1)
    let near = projection * SIMD4(0, 0, -0.1, 1)
    let far = projection * SIMD4(0, 0, -10_000, 1)
    #expect(abs(near.z / near.w - 1) < 1e-6)
    #expect(far.z / far.w > 0 && far.z / far.w < 1e-4)
    // The top of a 90 degree frustum is y = -z.
    let top = projection * SIMD4(0, 1, -1, 1)
    #expect(abs(top.y / top.w - 1) < 1e-6)
  }

  @Test func yawAndPitchFollowConventions() {
    #expect(isClose(Look.forward(yaw: 0, pitch: 0), SIMD3(0, 0, -1)))
    #expect(isClose(Look.forward(yaw: .pi / 2, pitch: 0), SIMD3(-1, 0, 0)))
    #expect(Look.forward(yaw: 0, pitch: 0.5).y > 0)
    #expect(isClose(Look.right(yaw: 0), SIMD3(1, 0, 0)))
    #expect(abs(Look.yaw(facing: Look.forward(yaw: 1, pitch: 0.3)) - 1) < 1e-5)
  }

  @Test func rotationMatricesAgreeWithForward() {
    let rotation = simd_float4x4(yaw: 0.7) * simd_float4x4(pitch: -0.4)
    let rotated = rotation * SIMD4(0, 0, -1, 0)
    let expected = Look.forward(yaw: 0.7, pitch: -0.4)
    #expect(isClose(SIMD3(rotated.x, rotated.y, rotated.z), expected))
  }

  @Test func lookClampsPitchAndWrapsYaw() {
    let result = Look.applying(SIMD2(0.2, 10), yaw: .pi - 0.1, pitch: 0)
    #expect(result.pitch == Conventions.maximumPitch)
    #expect(abs(result.yaw - (-.pi + 0.1)) < 1e-5)
  }

  @Test func angleInterpolationTakesTheShortWay() {
    let halfway = lerpAngle(.pi - 0.1, -.pi + 0.1, 0.5)
    #expect(abs(abs(halfway) - .pi) < 1e-5)
  }
}
