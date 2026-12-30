/// What the GPU can do, filled in by FMRender from feature queries, never from device names.
public struct RenderCapabilities: Sendable, Equatable {
  /// `supportsFamily(.metal4)`.
  public var metal4: Bool
  /// `supportsFamily(.apple9)`.
  public var apple9: Bool
  public var raytracing: Bool
  public var placementSparse: Bool
  /// MetalFX effects that can encode with Metal 4.
  public var temporalScaling: Bool
  public var denoisedTemporalScaling: Bool
  public var spatialScaling: Bool
  public var frameInterpolation: Bool
  /// Supported output-to-input scale of the temporal scaler; `nil` without it.
  public var temporalScaleRange: ClosedRange<Float>?

  /// Creates a capability value; the default supports nothing.
  public init(
    metal4: Bool = false, apple9: Bool = false, raytracing: Bool = false,
    placementSparse: Bool = false, temporalScaling: Bool = false,
    denoisedTemporalScaling: Bool = false, spatialScaling: Bool = false,
    frameInterpolation: Bool = false, temporalScaleRange: ClosedRange<Float>? = nil
  ) {
    self.metal4 = metal4
    self.apple9 = apple9
    self.raytracing = raytracing
    self.placementSparse = placementSparse
    self.temporalScaling = temporalScaling
    self.denoisedTemporalScaling = denoisedTemporalScaling
    self.spatialScaling = spatialScaling
    self.frameInterpolation = frameInterpolation
    self.temporalScaleRange = temporalScaleRange
  }

  /// How much of the game this GPU can run.
  public var tier: RenderTier {
    guard metal4 else { return .unsupported }
    return apple9 && raytracing ? .full : .baseline
  }
}

/// A level of rendering support.
public enum RenderTier: Sendable, Equatable {
  /// No Metal 4: show the unsupported screen.
  case unsupported
  /// Metal 4 without the Apple9 ray-traced path. Enough until milestone 3.
  case baseline
  case full
}

/// How the scene reaches the output resolution.
public enum UpscalingMode: Sendable, Equatable {
  case native
  /// MetalFX temporal; falls back to native when unsupported.
  case temporal
}

/// Choices that can change between frames.
public struct RenderSettings: Sendable, Equatable {
  public var upscaling: UpscalingMode
  /// Input size over output size per axis when upscaling; the renderer clamps it.
  public var renderScale: Float
  public var exposure: Float
  /// Turns off weapon bob and explosion distortion.
  public var reducesMotion: Bool

  /// Creates settings.
  public init(
    upscaling: UpscalingMode = .temporal, renderScale: Float = 0.67, exposure: Float = 1,
    reducesMotion: Bool = false
  ) {
    self.upscaling = upscaling
    self.renderScale = renderScale
    self.exposure = exposure
    self.reducesMotion = reducesMotion
  }
}

/// Where the camera is for one rendered frame.
public struct CameraPose: Sendable, Equatable {
  /// The eye.
  public var position: SIMD3<Float>
  public var yaw: Float
  public var pitch: Float
  /// Full vertical angle in radians.
  public var verticalFieldOfView: Float
  public var nearPlane: Float

  /// Creates a camera pose.
  public init(
    position: SIMD3<Float>, yaw: Float = 0, pitch: Float = 0,
    verticalFieldOfView: Float = 65 * .pi / 180, nearPlane: Float = 0.05
  ) {
    self.position = position
    self.yaw = yaw
    self.pitch = pitch
    self.verticalFieldOfView = verticalFieldOfView
    self.nearPlane = nearPlane
  }
}

/// Everything that changes from one rendered frame to the next.
public struct RenderFrame: Sendable {
  /// Already interpolated for display.
  public var snapshot: WorldSnapshot
  /// The app takes the position from the interpolated snapshot, and yaw and pitch from the
  /// latest tick plus the look input not yet simulated.
  public var camera: CameraPose
  /// Seconds for water and sky animation. Does not advance while paused.
  ///
  /// `FMFrameUniforms.deltaTime` is the change in this value since the previously rendered
  /// frame: 0 while paused and on the first frame.
  public var time: Double
  public var settings: RenderSettings

  /// Creates a frame description.
  public init(
    snapshot: WorldSnapshot, camera: CameraPose, time: Double,
    settings: RenderSettings = RenderSettings()
  ) {
    self.snapshot = snapshot
    self.camera = camera
    self.time = time
    self.settings = settings
  }
}
