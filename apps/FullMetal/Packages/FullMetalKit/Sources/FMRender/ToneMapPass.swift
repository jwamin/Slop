#if !targetEnvironment(simulator)
  import FMShaderTypes
  import Metal

  /// Maps the resolved HDR image onto the output texture.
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
      // `source` may be the upscaler's output.
      encoder.waitForFence(context.fence, beforeEncoderStages: .fragment)
      context.arguments.setAddress(context.frameAddress, index: FMBufferIndexFrame)
      context.arguments.setTexture(source.gpuResourceID, index: FMTextureIndexColor)
      encoder.setArgumentTable(context.arguments, stages: [.vertex, .fragment])
      encoder.setRenderPipelineState(pipeline)
      encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: 3)
    }
  }
#endif
