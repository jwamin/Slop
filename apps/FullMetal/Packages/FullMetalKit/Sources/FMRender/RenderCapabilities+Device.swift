import FMCore
import Metal

#if !targetEnvironment(simulator)
  import MetalFX
#endif

/// The raw feature queries behind `RenderCapabilities`, separate so that tests can fake them.
struct DeviceFeatures: Equatable {
  var metal4 = false
  var apple9 = false
  var raytracing = false
  var placementSparse = false
  var temporalScaling = false
  var denoisedTemporalScaling = false
  var spatialScaling = false
  var frameInterpolation = false
  var minimumTemporalScale: Float = 0
  var maximumTemporalScale: Float = 0
}

extension RenderCapabilities {
  /// Queries what `device` can do. In the simulator this supports nothing.
  public init(device: any MTLDevice) {
    var features = DeviceFeatures()
    #if !targetEnvironment(simulator)
      features.metal4 = device.supportsFamily(.metal4)
      features.apple9 = device.supportsFamily(.apple9)
      features.raytracing = device.supportsRaytracing
      features.placementSparse = device.supportsPlacementSparse
      features.temporalScaling = MTLFXTemporalScalerDescriptor.supportsMetal4FX(device)
      features.denoisedTemporalScaling =
        MTLFXTemporalDenoisedScalerDescriptor.supportsMetal4FX(device)
      features.spatialScaling = MTLFXSpatialScalerDescriptor.supportsMetal4FX(device)
      features.frameInterpolation = MTLFXFrameInterpolatorDescriptor.supportsMetal4FX(device)
      if features.temporalScaling {
        features.minimumTemporalScale =
          MTLFXTemporalScalerDescriptor.supportedInputContentMinScale(device: device)
        features.maximumTemporalScale =
          MTLFXTemporalScalerDescriptor.supportedInputContentMaxScale(device: device)
      }
    #endif
    self.init(features: features)
  }

  init(features: DeviceFeatures) {
    var scaleRange: ClosedRange<Float>?
    if features.temporalScaling,
      features.minimumTemporalScale <= features.maximumTemporalScale
    {
      scaleRange = features.minimumTemporalScale...features.maximumTemporalScale
    }
    self.init(
      metal4: features.metal4, apple9: features.apple9, raytracing: features.raytracing,
      placementSparse: features.placementSparse, temporalScaling: features.temporalScaling,
      denoisedTemporalScaling: features.denoisedTemporalScaling,
      spatialScaling: features.spatialScaling, frameInterpolation: features.frameInterpolation,
      temporalScaleRange: scaleRange
    )
  }
}
