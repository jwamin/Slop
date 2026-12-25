import FMCore
import Testing

@testable import FMRender

struct CapabilitiesTests {
  @Test func noMetal4IsUnsupported() {
    let features = DeviceFeatures(apple9: true, raytracing: true)
    #expect(RenderCapabilities(features: features).tier == .unsupported)
  }

  @Test func metal4WithoutTheRayTracedPathIsBaseline() {
    #expect(RenderCapabilities(features: DeviceFeatures(metal4: true)).tier == .baseline)
    let noRays = DeviceFeatures(metal4: true, apple9: true)
    #expect(RenderCapabilities(features: noRays).tier == .baseline)
  }

  @Test func apple9WithRayTracingIsFull() {
    let features = DeviceFeatures(metal4: true, apple9: true, raytracing: true)
    #expect(RenderCapabilities(features: features).tier == .full)
  }

  @Test func scaleRangeNeedsTemporalScaling() {
    var features = DeviceFeatures(metal4: true, minimumTemporalScale: 1, maximumTemporalScale: 3)
    #expect(RenderCapabilities(features: features).temporalScaleRange == nil)
    features.temporalScaling = true
    #expect(RenderCapabilities(features: features).temporalScaleRange == 1...3)
  }
}
