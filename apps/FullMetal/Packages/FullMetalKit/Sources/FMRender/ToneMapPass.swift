#if !targetEnvironment(simulator)
  import FMShaderTypes
  import Metal

  /// Maps the resolved HDR image onto the output texture, bent by any explosions' shockwaves.
  final class ToneMapPass {
    private let pipeline: any MTLRenderPipelineState

    init(pipelines: PipelineFactory, outputFormat: MTLPixelFormat) throws {
      pipeline = try pipelines.makePipeline(
        vertex: "fmFullscreenVertex", fragment: "fmToneMapFragment",
        colorFormats: [outputFormat])
    }

    func encode(
      _ context: FrameContext, source: any MTLTexture, output: any MTLTexture,
      into commandBuffer: any MTL4CommandBuffer
    ) throws {
      let descriptor = MTL4RenderPassDescriptor()
      descriptor.colorAttachments[0].texture = output
      descriptor.colorAttachments[0].loadAction = .dontCare
      descriptor.colorAttachments[0].storeAction = .store
      let encoder = try commandBuffer.makeSceneEncoder(descriptor, label: "tone map")
      defer { encoder.endEncoding() }
      // `source` may be the upscaler's output. The shockwaves also read the scene depth, at
      // render size. Its writers are earlier fragment stages, so the pass's opening barrier
      // (queue stages before `.fragment`, visibility `.device`) makes it visible here. The
      // depth texture and the shockwave buffers are in the renderer's residency set.
      encoder.waitForFence(context.fence, beforeEncoderStages: .fragment)
      context.arguments.setAddress(context.frameAddress, index: FMBufferIndexFrame)
      context.arguments.setAddress(context.shockwavesAddress, index: FMBufferIndexShockwaves)
      context.arguments.setTexture(source.gpuResourceID, index: FMTextureIndexColor)
      context.arguments.setTexture(
        context.targets.depth.gpuResourceID, index: FMTextureIndexDepth)
      encoder.setArgumentTable(context.arguments, stages: [.vertex, .fragment])
      encoder.setRenderPipelineState(pipeline)
      encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: 3)
    }
  }
#endif
