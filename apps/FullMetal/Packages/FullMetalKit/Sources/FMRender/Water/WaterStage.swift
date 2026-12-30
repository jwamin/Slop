#if !targetEnvironment(simulator)
  import Metal

  /// Draws the sea over the opaque scene, writing colour, motion and depth.
  ///
  /// It draws wherever the ground of the level's heightfield lies below the moving surface,
  /// out to the horizon. The shader reads the colour behind it from the attachment, so it
  /// needs no copy of the scene and no barrier inside the pass.
  final class WaterStage: RenderStage {
    private let surface: any MTLRenderPipelineState
    private let writeDepth: any MTLDepthStencilState

    init(device: any MTLDevice, pipelines: PipelineFactory) throws {
      surface = try pipelines.makePipeline(
        vertex: "fmWaterVertex", fragment: "fmWaterFragment",
        colorFormats: [FrameTargets.colorFormat, FrameTargets.motionFormat])
      writeDepth = try device.makeDepthState(compare: .greater, write: true)
    }

    func encode(_ context: FrameContext, into commandBuffer: any MTL4CommandBuffer) throws {
      let encoder = try commandBuffer.makeSceneEncoder(
        context.targets.makePassDescriptor(clear: false), label: "water")
      defer { encoder.endScenePass(context) }
      context.bindSceneBuffers()
      encoder.setArgumentTable(context.arguments, stages: [.vertex, .fragment])
      encoder.setRenderPipelineState(surface)
      encoder.setDepthStencilState(writeDepth)
      encoder.setCullMode(.none)
      encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: 6)
    }
  }
#endif
