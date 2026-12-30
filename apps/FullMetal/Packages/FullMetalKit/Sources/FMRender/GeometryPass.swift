#if !targetEnvironment(simulator)
  import FMShaderTypes
  import Metal

  /// Clears the targets, then draws the opaque geometry and the sky behind it.
  final class GeometryPass {
    private let opaque: any MTLRenderPipelineState
    private let sky: any MTLRenderPipelineState
    private let writeDepth: any MTLDepthStencilState
    private let skyDepth: any MTLDepthStencilState

    init(device: any MTLDevice, pipelines: PipelineFactory) throws {
      let formats = [FrameTargets.colorFormat, FrameTargets.motionFormat]
      opaque = try pipelines.makePipeline(
        vertex: "fmSceneVertex", fragment: "fmSceneFragment", colorFormats: formats)
      sky = try pipelines.makePipeline(
        vertex: "fmSkyVertex", fragment: "fmSkyFragment", colorFormats: formats)
      writeDepth = try device.makeDepthState(compare: .greater, write: true)
      // The sky is drawn at depth 0, so it passes only where nothing was drawn.
      skyDepth = try device.makeDepthState(compare: .greaterEqual, write: false)
    }

    func encode(_ context: FrameContext, into commandBuffer: any MTL4CommandBuffer) throws {
      let encoder = try commandBuffer.makeSceneEncoder(
        context.targets.makePassDescriptor(clear: true), label: "geometry")
      defer { encoder.endScenePass(context) }
      // The last frame's upscaler may still be reading the targets this pass clears.
      encoder.waitForFence(context.fence, beforeEncoderStages: .fragment)
      context.bindSceneBuffers()
      encoder.setArgumentTable(context.arguments, stages: [.vertex, .fragment])
      encoder.setFrontFacing(.counterClockwise)

      encoder.setRenderPipelineState(opaque)
      encoder.setDepthStencilState(writeDepth)
      encoder.draw(context.staticItems, instances: context.scene.staticInstances, context)
      encoder.draw(context.dynamicItems, instances: context.dynamicInstances, context)

      encoder.setRenderPipelineState(sky)
      encoder.setDepthStencilState(skyDepth)
      encoder.setCullMode(.none)
      encoder.drawPrimitives(primitiveType: .triangle, vertexStart: 0, vertexCount: 3)
    }
  }

  extension MTL4RenderCommandEncoder {
    /// Draws the opaque items among `items`.
    fileprivate func draw(
      _ items: [DrawItem], instances: any MTLBuffer, _ context: FrameContext
    ) {
      context.arguments.setAddress(instances.gpuAddress, index: FMBufferIndexInstances)
      // Neighbouring entries that place the same mesh alike are drawn together.
      var index = items.startIndex
      while index < items.endIndex {
        let item = items[index]
        var count = 1
        while index + count < items.endIndex, items[index + count].mesh == item.mesh,
          items[index + count].instance == item.instance + count,
          items[index + count].flags == item.flags
        {
          count += 1
        }
        index += count
        guard !item.isGlass else { continue }
        setCullMode(item.isTwoSided ? .none : .back)
        draw(item, scene: context.scene, count: count)
      }
    }

    /// Draws one item. The caller has bound its instance buffer.
    func draw(_ item: DrawItem, scene: SceneBuffers, count: Int = 1) {
      let range = scene.ranges[item.mesh]
      guard range.indexCount > 0 else { return }
      let offset = range.firstIndex * MemoryLayout<UInt32>.stride
      drawIndexedPrimitives(
        primitiveType: .triangle, indexCount: range.indexCount, indexType: .uint32,
        indexBuffer: scene.indices.gpuAddress + UInt64(offset),
        indexBufferLength: range.indexCount * MemoryLayout<UInt32>.stride,
        instanceCount: count, baseVertex: range.baseVertex, baseInstance: item.instance)
    }
  }

  extension MTLDevice {
    func makeDepthState(
      compare: MTLCompareFunction, write: Bool
    ) throws -> any MTLDepthStencilState {
      let descriptor = MTLDepthStencilDescriptor()
      descriptor.depthCompareFunction = compare
      descriptor.isDepthWriteEnabled = write
      guard let state = makeDepthStencilState(descriptor: descriptor) else {
        throw RendererError.creationFailed("depth state")
      }
      return state
    }
  }
#endif
