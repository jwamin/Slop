import FMCore
import Testing

@testable import FMRender

struct UpscalingTests {
  private let range: ClosedRange<Float> = 1...3

  @Test func jitterFollowsTheHaltonSequenceAndRepeats() {
    let expected: [SIMD2<Float>] = [
      SIMD2(0, -1.0 / 6), SIMD2(-0.25, 1.0 / 6), SIMD2(0.25, -7.0 / 18), SIMD2(-0.375, -1.0 / 18),
    ]
    for (index, value) in expected.enumerated() {
      let jitter = Upscaling.jitter(frameIndex: UInt32(index), phaseCount: 18)
      #expect(abs(jitter.x - value.x) < 1e-6 && abs(jitter.y - value.y) < 1e-6, "\(index)")
    }
    let cycle = (0..<18).map { Upscaling.jitter(frameIndex: UInt32($0), phaseCount: 18) }
    #expect(Set(cycle).count == 18)
    #expect(cycle.allSatisfy { abs($0.x) <= 0.5 && abs($0.y) <= 0.5 })
    #expect(Upscaling.jitter(frameIndex: 18, phaseCount: 18) == cycle[0])
    #expect(Upscaling.jitter(frameIndex: .max, phaseCount: 18) == cycle[Int(UInt32.max % 18)])
  }

  @Test func jitterPhasesGrowWithTheScale() {
    #expect(Upscaling.jitterPhaseCount(renderWidth: 1920, outputWidth: 1920) == 8)
    #expect(Upscaling.jitterPhaseCount(renderWidth: 1286, outputWidth: 1920) == 18)
    #expect(Upscaling.jitterPhaseCount(renderWidth: 640, outputWidth: 1920) == 72)
  }

  @Test func renderSizeIsTheScaledOutput() {
    let output = SIMD2(1920, 1080)
    #expect(Upscaling.renderSize(output: output, scale: 0.67, range: range) == SIMD2(1286, 724))
    #expect(Upscaling.renderSize(output: output, scale: 0.5, range: range) == SIMD2(960, 540))
  }

  @Test func renderScaleIsClampedToTheDeviceRange() {
    let output = SIMD2(1001, 601)
    // Rounded up, so that output over input stays at most 3.
    #expect(Upscaling.renderSize(output: output, scale: 0.1, range: range) == SIMD2(334, 201))
    #expect(Upscaling.renderSize(output: output, scale: 2, range: range) == output)
    #expect(Upscaling.renderSize(output: output, scale: 1, range: 1.5...2) == SIMD2(667, 400))
    #expect(Upscaling.renderSize(output: output, scale: .nan, range: range) == SIMD2(671, 403))
    #expect(Upscaling.renderSize(output: SIMD2(1, 1), scale: 0.1, range: range) == SIMD2(1, 1))
  }

  @Test func debugToggleReadsArgumentsBeforeTheEnvironment() {
    let mode = Upscaling.modeOverride
    #expect(mode([], [:]) == nil)
    #expect(mode([], ["FM_UPSCALING": "native"]) == .native)
    #expect(mode(["app", "-FMUpscaling", "temporal"], ["FM_UPSCALING": "native"]) == .temporal)
    #expect(mode(["app", "-FMUpscaling"], [:]) == nil)
    #expect(mode([], ["FM_UPSCALING": "off"]) == nil)
  }
}
