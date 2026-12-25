#if !targetEnvironment(simulator)
  import FMCore
  import Metal
  import MetalFX
  import OSLog

  /// Draws at a reduced size with a jittered camera and scales up with MetalFX.
  ///
  /// Frames that ask for native rendering, and all frames where the scaler is unsupported or
  /// cannot be made, are drawn at output size without jitter.
  final class TemporalResolver: FrameResolver {
    private let device: any MTLDevice
    private let compiler: any MTL4Compiler
    private let scaleRange: ClosedRange<Float>?
    private let modeOverride: UpscalingMode?

    /// What the current frame's settings ask for, and what `resize` last built.
    private var wantsScaler = false
    private var builtForScaler = false
    /// Sizes for which MetalFX returned no scaler.
    private var failed: (render: SIMD2<Int>, output: SIMD2<Int>)?

    private var scaler: (any MTL4FXTemporalScaler)?
    /// The upscaled HDR image, at output size.
    private(set) var output: (any MTLTexture)?
    private var phaseCount = 1
    /// The offset given out for the frame being encoded.
    private var currentJitter = SIMD2<Float>.zero

    init(
      device: any MTLDevice, compiler: any MTL4Compiler, capabilities: RenderCapabilities,
      modeOverride: UpscalingMode? = nil
    ) {
      self.device = device
      self.compiler = compiler
      scaleRange = capabilities.temporalScaling ? capabilities.temporalScaleRange : nil
      self.modeOverride = modeOverride
    }

    var needsResize: Bool { wantsScaler != builtForScaler }

    /// Whether frames are currently upscaled.
    var isUpscaling: Bool { scaler != nil }

    func renderSize(for outputSize: SIMD2<Int>, settings: RenderSettings) -> SIMD2<Int> {
      wantsScaler = false
      guard let scaleRange, (modeOverride ?? settings.upscaling) == .temporal else {
        return outputSize
      }
      let size = Upscaling.renderSize(
        output: outputSize, scale: settings.renderScale, range: scaleRange)
      if let failed, failed.render == size, failed.output == outputSize { return outputSize }
      wantsScaler = true
      return size
    }

    func jitter(frameIndex: UInt32) -> SIMD2<Float> {
      currentJitter =
        scaler == nil ? .zero : Upscaling.jitter(frameIndex: frameIndex, phaseCount: phaseCount)
      return currentJitter
    }

    func resize(renderSize: SIMD2<Int>, outputSize: SIMD2<Int>, residency: Residency) throws {
      if let output { residency.remove(output) }
      output = nil
      scaler = nil
      builtForScaler = wantsScaler
      guard wantsScaler else { return }

      guard let scaler = makeScaler(renderSize: renderSize, outputSize: outputSize) else {
        Logger(subsystem: "FMRender", category: "upscaling")
          .error("no temporal scaler; drawing at native size")
        // The next frame asks for the native size, which rebuilds the targets.
        failed = (renderSize, outputSize)
        return
      }
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: FrameTargets.colorFormat, width: outputSize.x, height: outputSize.y,
        mipmapped: false)
      descriptor.usage = scaler.outputTextureUsage.union(.shaderRead)
      descriptor.storageMode = .private
      guard let texture = device.makeTexture(descriptor: descriptor) else {
        throw RendererError.creationFailed("upscaled color")
      }
      texture.label = "upscaled color"
      residency.add(texture)

      scaler.motionVectorScaleX = Float(renderSize.x)
      scaler.motionVectorScaleY = Float(renderSize.y)
      scaler.isDepthReversed = true
      self.scaler = scaler
      output = texture
      phaseCount = Upscaling.jitterPhaseCount(
        renderWidth: renderSize.x, outputWidth: outputSize.x)
    }

    private func makeScaler(
      renderSize: SIMD2<Int>, outputSize: SIMD2<Int>
    ) -> (any MTL4FXTemporalScaler)? {
      let descriptor = MTLFXTemporalScalerDescriptor()
      descriptor.colorTextureFormat = FrameTargets.colorFormat
      descriptor.depthTextureFormat = FrameTargets.depthFormat
      descriptor.motionTextureFormat = FrameTargets.motionFormat
      descriptor.outputTextureFormat = FrameTargets.colorFormat
      descriptor.inputWidth = renderSize.x
      descriptor.inputHeight = renderSize.y
      descriptor.outputWidth = outputSize.x
      descriptor.outputHeight = outputSize.y
      return descriptor.makeTemporalScaler(device: device, compiler: compiler)
    }

    func encode(
      _ context: FrameContext, into commandBuffer: any MTL4CommandBuffer
    ) throws -> any MTLTexture {
      let targets = context.targets
      guard let scaler, let output else { return targets.color }
      // The scaler reads and writes outside the queue's barriers: the fence orders it after
      // the scene passes, and before the tone map and the next frame's scene passes.
      scaler.fence = context.fence
      scaler.colorTexture = targets.color
      scaler.depthTexture = targets.depth
      scaler.motionTexture = targets.motion
      scaler.outputTexture = output
      // MetalFX takes the offset that undoes the jitter.
      scaler.jitterOffsetX = -currentJitter.x
      scaler.jitterOffsetY = -currentJitter.y
      scaler.reset = context.resetHistory
      scaler.encode(commandBuffer: commandBuffer)
      return output
    }
  }
#endif
