#if !targetEnvironment(simulator)
  import FMShaderTypes
  import Metal
  import simd

  /// Blends glass over the scene, farthest first. Glass writes neither depth nor motion.
  final class GlassStage: RenderStage {
    private let pipeline: any MTLRenderPipelineState
    private let testDepth: any MTLDepthStencilState

    init(device: any MTLDevice, pipelines: PipelineFactory) throws {
      pipeline = try pipelines.makePipeline(
        vertex: "fmSceneVertex", fragment: "fmGlassFragment",
        colorFormats: [FrameTargets.colorFormat, FrameTargets.motionFormat],
        blending: .overScene)
      testDepth = try device.makeDepthState(compare: .greater, write: false)
    }

    func encode(_ context: FrameContext, into commandBuffer: any MTL4CommandBuffer) throws {
      let camera = context.uniforms.cameraPosition
      let items =
        (context.scene.staticItems.map { ($0, context.scene.staticInstances) }
        + context.dynamicItems.map { ($0, context.dynamicInstances) })
        .filter { $0.0.isGlass }
        .sorted {
          simd_distance_squared($0.0.position, camera)
            > simd_distance_squared($1.0.position, camera)
        }
      guard !items.isEmpty else { return }

      let encoder = try commandBuffer.makeSceneEncoder(
        context.targets.makePassDescriptor(clear: false), label: "glass")
      defer { encoder.endEncoding() }
      context.bindSceneBuffers()
      encoder.setArgumentTable(context.arguments, stages: [.vertex, .fragment])
      encoder.setFrontFacing(.counterClockwise)
      encoder.setRenderPipelineState(pipeline)
      encoder.setDepthStencilState(testDepth)
      encoder.setCullMode(.back)
      for (item, instances) in items {
        context.arguments.setAddress(instances.gpuAddress, index: FMBufferIndexInstances)
        encoder.draw(item, scene: context.scene)
      }
    }
  }
#endif
