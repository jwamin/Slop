#if !targetEnvironment(simulator)
  import FMShaderTypes
  import Metal

  /// Blends glass over the scene with weighted blended order-independent transparency.
  ///
  /// The result does not depend on the order of instances or of triangles within a mesh, so
  /// a level may merge its glass into one mesh. Glass writes neither depth nor motion.
  final class GlassStage: RenderStage {
    private static let accumulationFormat = MTLPixelFormat.rgba16Float
    private static let revealageFormat = MTLPixelFormat.r16Float

    private let device: any MTLDevice
    private let accumulate: any MTLRenderPipelineState
    private let composite: any MTLRenderPipelineState
    private let testDepth: any MTLDepthStencilState
    /// Weighted colour and weight, summed.
    private var accumulation: (any MTLTexture)?
    /// How much of the scene still shows through.
    private var revealage: (any MTLTexture)?

    init(device: any MTLDevice, pipelines: PipelineFactory) throws {
      self.device = device
      accumulate = try pipelines.makePipeline(
        vertex: "fmSceneVertex", fragment: "fmGlassFragment",
        colorFormats: [Self.accumulationFormat, Self.revealageFormat],
        blending: .accumulateTransparency)
      composite = try pipelines.makePipeline(
        vertex: "fmFullscreenVertex", fragment: "fmGlassCompositeFragment",
        colorFormats: [FrameTargets.colorFormat], blending: .alpha)
      testDepth = try device.makeDepthState(compare: .greater, write: false)
    }

    func resize(to size: SIMD2<Int>, residency: Residency) throws {
      for old in [accumulation, revealage].compactMap(\.self) {
        residency.remove(old)
      }
      accumulation = try FrameTargets.makeTexture(
        device: device, format: Self.accumulationFormat, size: size, label: "glass accumulation")
      revealage = try FrameTargets.makeTexture(
        device: device, format: Self.revealageFormat, size: size, label: "glass revealage")
      for new in [accumulation, revealage].compactMap(\.self) {
        residency.add(new)
      }
    }

    func encode(_ context: FrameContext, into commandBuffer: any MTL4CommandBuffer) throws {
      let staticGlass = context.scene.staticItems.filter(\.isGlass)
      let dynamicGlass = context.dynamicItems.filter(\.isGlass)
      guard !staticGlass.isEmpty || !dynamicGlass.isEmpty else { return }
      guard let accumulation, let revealage else {
        throw RendererError.creationFailed("glass targets")
      }

      try encodeAccumulation(
        context, staticGlass: staticGlass, dynamicGlass: dynamicGlass,
        targets: [accumulation, revealage], into: commandBuffer)

      let descriptor = MTL4RenderPassDescriptor()
      descriptor.colorAttachments[0].texture = context.targets.color
      descriptor.colorAttachments[0].loadAction = .load
      descriptor.colorAttachments[0].storeAction = .store
      let encoder = try commandBuffer.makeSceneEncoder(descriptor, label: "glass composite")
      defer { encoder.endScenePass(context) }
      context.arguments.setTexture(accumulation.gpuResourceID, index: FMTextureIndexColor)
      context.arguments.setTexture(revealage.gpuResourceID, index: FMTextureIndexAux)
      encoder.setArgumentTable(context.arguments, stages: [.vertex, .fragment])
      encoder.setRenderPipelineState(composite)
      encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: 3)
    }

    private func encodeAccumulation(
      _ context: FrameContext, staticGlass: [DrawItem], dynamicGlass: [DrawItem],
      targets: [any MTLTexture], into commandBuffer: any MTL4CommandBuffer
    ) throws {
      let descriptor = MTL4RenderPassDescriptor()
      let clears = [MTLClearColor(), MTLClearColor(red: 1, green: 0, blue: 0, alpha: 0)]
      for (index, texture) in targets.enumerated() {
        descriptor.colorAttachments[index].texture = texture
        descriptor.colorAttachments[index].loadAction = .clear
        descriptor.colorAttachments[index].storeAction = .store
        descriptor.colorAttachments[index].clearColor = clears[index]
      }
      descriptor.depthAttachment.texture = context.targets.depth
      descriptor.depthAttachment.loadAction = .load
      descriptor.depthAttachment.storeAction = .store

      let encoder = try commandBuffer.makeSceneEncoder(descriptor, label: "glass")
      defer { encoder.endScenePass(context) }
      context.bindSceneBuffers()
      encoder.setArgumentTable(context.arguments, stages: [.vertex, .fragment])
      encoder.setFrontFacing(.counterClockwise)
      encoder.setRenderPipelineState(accumulate)
      encoder.setDepthStencilState(testDepth)
      for (items, instances) in [
        (staticGlass, context.scene.staticInstances), (dynamicGlass, context.dynamicInstances),
      ] {
        context.arguments.setAddress(instances.gpuAddress, index: FMBufferIndexInstances)
        for item in items {
          encoder.setCullMode(item.isTwoSided ? .none : .back)
          encoder.draw(item, scene: context.scene)
        }
      }
    }
  }
#endif
