#if !targetEnvironment(simulator)
  import FMCore
  import FMShaderTypes
  import Foundation
  import Metal
  import QuartzCore
  import simd

  /// Draws `RenderFrame`s with Metal 4.
  ///
  /// Use it from one thread. To drive it from a `CAMetalDisplayLink`, call `configure(_:)`
  /// once, keep the layer's `drawableSize` up to date, and pass each update's drawable to
  /// `draw(_:to:)`. Targets follow the drawable's size.
  public final class Renderer {
    /// The pixel format of the drawable or offscreen texture.
    public static let outputPixelFormat = MTLPixelFormat.bgra8Unorm_srgb
    static let framesInFlight = 3
    private static let timeoutMilliseconds: UInt64 = 2_000

    /// What the device can do.
    public let capabilities: RenderCapabilities

    /// The first error the GPU reported, if any. Later `draw` and `render` calls throw it.
    public var gpuErrorDescription: String? { status.errorDescription }

    /// Per-frame CPU-written data, reused once the GPU has finished with it.
    private struct Slot {
      let allocator: any MTL4CommandAllocator
      let uniforms: any MTLBuffer
      let lights: any MTLBuffer
      let shockwaves: any MTLBuffer
      var instances: any MTLBuffer
      var instanceCapacity: Int
    }

    let device: any MTLDevice
    private let world: WorldData
    private let queue: any MTL4CommandQueue
    private var commandBuffer: any MTL4CommandBuffer
    private let arguments: any MTL4ArgumentTable
    private let completion: any MTLSharedEvent
    private let fence: any MTLFence
    private let status = GPUStatus()
    private let residency: Residency
    private let scene: SceneBuffers
    private let geometry: GeometryPass
    private let toneMap: ToneMapPass
    private var slots: [Slot] = []
    private var history = FrameHistory()
    /// Set when the targets are recreated; cleared once a frame that saw it is committed.
    private var needsHistoryReset = false
    /// Committed frames. The GPU signals `completion` with this number after each.
    private(set) var frameCount: UInt64 = 0
    private(set) var targets: FrameTargets?
    private var outputSize = SIMD2<Int>.zero
    private var offscreenOutput: (any MTLTexture)?
    private var attachedLayer: CAMetalLayer?

    /// Passes drawn after the opaque scene and sky, in order. Water goes before glass.
    var stages: [any RenderStage]
    /// Upscales with MetalFX, or draws natively. Replace only before the first frame.
    var resolver: any FrameResolver

    /// Compiles the pipelines and uploads the level.
    ///
    /// - Throws: `RendererError`, or Metal's error if a shader does not compile.
    public init(resources: RendererResources) throws {
      let device = resources.device
      self.device = device
      world = resources.world
      capabilities = RenderCapabilities(device: device)
      guard capabilities.tier != .unsupported else { throw RendererError.unsupportedDevice }

      guard
        let queue = device.makeMTL4CommandQueue(),
        let commandBuffer = device.makeCommandBuffer(),
        let completion = device.makeSharedEvent(),
        let fence = device.makeFence()
      else { throw RendererError.creationFailed("command queue") }
      self.queue = queue
      self.commandBuffer = commandBuffer
      self.completion = completion
      self.fence = fence

      let tableDescriptor = MTL4ArgumentTableDescriptor()
      tableDescriptor.maxBufferBindCount = FMBufferIndexShockwaves + 1
      tableDescriptor.maxTextureBindCount = FMTextureIndexAux + 1
      tableDescriptor.initializeBindings = true
      arguments = try device.makeArgumentTable(descriptor: tableDescriptor)

      residency = try Residency(device: device)
      scene = try SceneBuffers(world: resources.world, device: device, residency: residency)

      let pipelines = try PipelineFactory(device: device, library: resources.library)
      geometry = try GeometryPass(device: device, pipelines: pipelines)
      stages = [
        try WaterStage(device: device, pipelines: pipelines),
        try GlassStage(device: device, pipelines: pipelines),
      ]
      toneMap = try ToneMapPass(
        device: device, pipelines: pipelines, outputFormat: Self.outputPixelFormat)
      var modeOverride: UpscalingMode?
      #if DEBUG
        modeOverride = Upscaling.modeOverride(
          arguments: ProcessInfo.processInfo.arguments,
          environment: ProcessInfo.processInfo.environment)
      #endif
      resolver = TemporalResolver(
        device: device, compiler: pipelines.compiler, capabilities: capabilities,
        modeOverride: modeOverride)

      for index in 0..<Self.framesInFlight {
        guard let allocator = device.makeCommandAllocator() else {
          throw RendererError.creationFailed("command allocator")
        }
        let capacity = 64
        slots.append(
          Slot(
            allocator: allocator,
            uniforms: try residency.makeBuffer(
              device: device, length: MemoryLayout<FMFrameUniforms>.stride,
              label: "frame uniforms \(index)"),
            lights: try residency.makeBuffer(
              device: device,
              length: Int(FM_MAX_POINT_LIGHTS) * MemoryLayout<FMPointLight>.stride,
              label: "lights \(index)"),
            shockwaves: try residency.makeBuffer(
              device: device, length: MemoryLayout<FMShockwaveList>.stride,
              label: "shockwaves \(index)"),
            instances: try residency.makeBuffer(
              device: device, length: capacity * MemoryLayout<FMInstanceUniforms>.stride,
              label: "dynamic instances \(index)"),
            instanceCapacity: capacity))
      }
      residency.commit()
      queue.addResidencySet(residency.set)
    }

    deinit {
      // The GPU must not outlive the resources it reads.
      _ = completion.wait(untilSignaledValue: frameCount, timeoutMS: Self.timeoutMilliseconds)
    }

    /// Prepares a layer for this renderer. Its `drawableSize` stays the caller's job.
    public func configure(_ layer: CAMetalLayer) {
      layer.device = device
      layer.pixelFormat = Self.outputPixelFormat
      // Say what the pixels are, so that a wider screen does not stretch them past the inks.
      layer.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
      layer.framebufferOnly = true
      layer.maximumDrawableCount = Self.framesInFlight
      attach(layer)
    }

    /// Draws a frame into `drawable` and presents it.
    ///
    /// - Throws: `RendererError.invalidTarget` if the drawable does not have
    ///   `outputPixelFormat`, or another `RendererError`.
    public func draw(_ frame: RenderFrame, to drawable: any CAMetalDrawable) throws {
      guard drawable.texture.pixelFormat == Self.outputPixelFormat else {
        throw RendererError.invalidTarget
      }
      attach(drawable.layer)
      try encode(frame, output: drawable.texture) { submit in
        queue.waitForDrawable(drawable)
        submit()
        queue.signalDrawable(drawable)
        drawable.present()
      }
    }

    /// Draws a frame into an offscreen texture without presenting.
    ///
    /// The texture must have `outputPixelFormat` and `renderTarget` usage. Call
    /// `waitUntilIdle()` before reading it.
    public func render(_ frame: RenderFrame, into texture: any MTLTexture) throws {
      guard texture.pixelFormat == Self.outputPixelFormat, texture.usage.contains(.renderTarget)
      else { throw RendererError.invalidTarget }
      if offscreenOutput !== texture {
        try waitUntilIdle()
        if let old = offscreenOutput { residency.remove(old) }
        residency.add(texture)
        residency.commit()
        offscreenOutput = texture
      }
      try encode(frame, output: texture) { submit in submit() }
    }

    /// Blocks until the GPU has finished every committed frame.
    ///
    /// - Throws: `RendererError.timedOut`, or `.gpuFailure` for an error in any frame so far.
    public func waitUntilIdle() throws {
      guard
        completion.wait(untilSignaledValue: frameCount, timeoutMS: Self.timeoutMilliseconds),
        status.wait(timeout: Double(Self.timeoutMilliseconds) / 1_000)
      else { throw RendererError.timedOut }
      try checkStatus()
    }

    private func checkStatus() throws {
      if let message = status.errorDescription { throw RendererError.gpuFailure(message) }
    }

    private func attach(_ layer: CAMetalLayer) {
      guard attachedLayer !== layer else { return }
      if let old = attachedLayer { queue.removeResidencySet(old.residencySet) }
      queue.addResidencySet(layer.residencySet)
      attachedLayer = layer
    }

    private func resizeIfNeeded(output: SIMD2<Int>, settings: RenderSettings) throws {
      let size = resolver.renderSize(for: output, settings: settings)
      guard targets?.size != size || outputSize != output || resolver.needsResize else { return }
      try waitUntilIdle()
      // GPU validation keeps a pointer in a used command buffer to the heap of the scaler
      // that is about to be released, and crashes on reuse.
      guard let fresh = device.makeCommandBuffer() else {
        throw RendererError.creationFailed("command buffer")
      }
      commandBuffer = fresh
      targets?.all.forEach(residency.remove)
      targets = nil
      let new = try FrameTargets(device: device, size: size, residency: residency)
      try resolver.resize(renderSize: size, outputSize: output, residency: residency)
      for stage in stages {
        try stage.resize(to: size, residency: residency)
      }
      residency.commit()
      targets = new
      outputSize = output
      needsHistoryReset = true
    }

    private func encode(
      _ frame: RenderFrame, output: any MTLTexture, present: (_ submit: () -> Void) -> Void
    ) throws {
      try checkStatus()
      let outputSize = SIMD2(output.width, output.height)
      try resizeIfNeeded(output: outputSize, settings: frame.settings)
      try toneMap.prepare(residency: residency)
      guard let targets else { throw RendererError.creationFailed("render targets") }

      // Wait for the frame that last used this slot.
      let framesInFlight = UInt64(Self.framesInFlight)
      if frameCount >= framesInFlight {
        let finished = completion.wait(
          untilSignaledValue: frameCount - framesInFlight + 1,
          timeoutMS: Self.timeoutMilliseconds)
        guard finished else { throw RendererError.timedOut }
      }
      let slotIndex = Int(frameCount % framesInFlight)

      // History advances only when the frame is committed.
      var nextHistory = history
      let step = nextHistory.advance(
        frame, parts: world.scene.models,
        aspectRatio: Float(outputSize.x) / Float(outputSize.y), level: world.level)
      let items = try write(step.instances, slot: slotIndex)
      let frustum = Frustum(viewProjection: step.viewProjection)
      // A light outside the view lights nothing that is seen.
      // Explosions first, so that a lit level never crowds them out.
      let lights = Array(
        [step.lights, scene.lights].joined().lazy
          .filter { frustum.intersects(center: $0.position, radius: $0.radius) }
          .prefix(Int(FM_MAX_POINT_LIGHTS)))
      var uniforms = makeUniforms(frame, step: step, renderSize: targets.size)
      uniforms.pointLightCount = UInt32(lights.count)
      let slot = slots[slotIndex]
      lights.withUnsafeBytes { bytes in
        if let base = bytes.baseAddress {
          slot.lights.contents().copyMemory(from: base, byteCount: bytes.count)
        }
      }
      var shockwaves = FMShockwaveList()
      shockwaves.count = UInt32(step.shockwaves.count)
      withUnsafeMutableBytes(of: &shockwaves.waves) { bytes in
        step.shockwaves.withUnsafeBytes { bytes.copyMemory(from: $0) }
      }
      slot.shockwaves.contents().storeBytes(of: shockwaves, as: FMShockwaveList.self)
      slot.uniforms.contents().storeBytes(of: uniforms, as: FMFrameUniforms.self)

      let context = FrameContext(
        uniforms: uniforms, frameAddress: slot.uniforms.gpuAddress, targets: targets,
        scene: scene,
        staticItems: scene.staticItems.filter {
          frustum.intersects(
            center: SIMD3($0.bounds.x, $0.bounds.y, $0.bounds.z), radius: $0.bounds.w)
        },
        lightsAddress: slot.lights.gpuAddress, shockwavesAddress: slot.shockwaves.gpuAddress,
        dynamicInstances: slot.instances,
        dynamicItems: items,
        resetHistory: step.isReset || needsHistoryReset, fence: fence, arguments: arguments)

      slot.allocator.reset()
      commandBuffer.beginCommandBuffer(allocator: slot.allocator)
      do {
        try geometry.encode(context, into: commandBuffer)
        for stage in stages {
          try stage.encode(context, into: commandBuffer)
        }
        let resolved = try resolver.encode(context, into: commandBuffer)
        try toneMap.encode(context, source: resolved, output: output, into: commandBuffer)
      } catch {
        commandBuffer.endCommandBuffer()
        throw error
      }
      commandBuffer.endCommandBuffer()

      present {
        queue.commit([commandBuffer], options: status.makeCommitOptions())
      }
      frameCount += 1
      queue.signalEvent(completion, value: frameCount)
      history = nextHistory
      needsHistoryReset = false
    }

    /// Copies the moving instances into the slot's buffer, growing it if needed.
    private func write(_ instances: [DynamicInstance], slot: Int) throws -> [DrawItem] {
      let stride = MemoryLayout<FMInstanceUniforms>.stride
      if instances.count > slots[slot].instanceCapacity {
        let capacity = max(instances.count, slots[slot].instanceCapacity * 2)
        let buffer = try residency.makeBuffer(
          device: device, length: capacity * stride, label: "dynamic instances \(slot)")
        // The slot's previous frame has finished, so its buffer can go.
        residency.remove(slots[slot].instances)
        residency.commit()
        slots[slot].instances = buffer
        slots[slot].instanceCapacity = capacity
      }
      let buffer = slots[slot].instances
      return instances.enumerated().map { index, instance in
        let uniforms = FMInstanceUniforms(
          model: instance.model, previousModel: instance.previousModel,
          material: instance.material, highlight: instance.highlight)
        buffer.contents().storeBytes(
          of: uniforms, toByteOffset: index * stride, as: FMInstanceUniforms.self)
        return DrawItem(
          mesh: instance.mesh, instance: index,
          flags: world.scene.materials[instance.material].flags)
      }
    }

    private func makeUniforms(
      _ frame: RenderFrame, step: FrameHistory.Step, renderSize: SIMD2<Int>
    ) -> FMFrameUniforms {
      let size = SIMD2<Float>(Float(renderSize.x), Float(renderSize.y))
      let frameIndex = UInt32(truncatingIfNeeded: frameCount)
      let jitter = resolver.jitter(frameIndex: frameIndex)

      var uniforms = FMFrameUniforms()
      uniforms.view = step.view
      uniforms.projection = step.projection
      uniforms.viewProjection = step.viewProjection
      uniforms.jitteredViewProjection =
        simd_float4x4.projectionJitter(pixels: jitter, renderSize: size) * step.viewProjection
      uniforms.inverseViewProjection = uniforms.jitteredViewProjection.inverse
      uniforms.previousViewProjection = step.previousViewProjection
      uniforms.sky = world.scene.sky
      uniforms.cameraPosition = frame.camera.position
      uniforms.renderSize = size
      uniforms.outputSize = SIMD2(Float(outputSize.x), Float(outputSize.y))
      uniforms.jitter = jitter
      uniforms.time = Float(frame.time)
      uniforms.deltaTime = step.deltaTime
      uniforms.exposure = frame.settings.exposure
      uniforms.waterLevel = world.level.waterLevel
      uniforms.frameIndex = frameIndex
      return uniforms
    }
  }
#endif
