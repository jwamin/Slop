#if !targetEnvironment(simulator)
  import Metal

  extension MTL4CommandBuffer {
    /// Starts a render pass that waits for earlier passes' fragment, compute and copy work.
    ///
    /// Passes share the scene targets, across frames too, and Metal 4 tracks no hazards.
    /// Attachments and fragment reads are covered. A pass whose vertex stage reads something
    /// an earlier pass wrote adds `.vertex` to `beforeStages`.
    func makeSceneEncoder(
      _ descriptor: MTL4RenderPassDescriptor, label: String, beforeStages: MTLStages = .fragment
    ) throws -> any MTL4RenderCommandEncoder {
      guard let encoder = makeRenderCommandEncoder(descriptor: descriptor) else {
        throw RendererError.creationFailed(label)
      }
      encoder.label = label
      encoder.barrier(
        afterQueueStages: [.fragment, .dispatch, .blit], beforeStages: beforeStages,
        visibilityOptions: .device)
      return encoder
    }
  }

  extension MTL4RenderCommandEncoder {
    /// Ends a pass that wrote scene targets, so that fence waiters see what it wrote.
    func endScenePass(_ context: FrameContext) {
      updateFence(context.fence, afterEncoderStages: .fragment)
      endEncoding()
    }
  }

  extension FrameTargets {
    /// A pass into the scene targets, either clearing them or keeping their contents.
    func makePassDescriptor(clear: Bool) -> MTL4RenderPassDescriptor {
      let descriptor = MTL4RenderPassDescriptor()
      for (index, texture) in [color, motion].enumerated() {
        descriptor.colorAttachments[index].texture = texture
        descriptor.colorAttachments[index].loadAction = clear ? .clear : .load
        descriptor.colorAttachments[index].storeAction = .store
        descriptor.colorAttachments[index].clearColor = MTLClearColor()
      }
      descriptor.depthAttachment.texture = depth
      descriptor.depthAttachment.loadAction = clear ? .clear : .load
      descriptor.depthAttachment.storeAction = .store
      descriptor.depthAttachment.clearDepth = 0
      return descriptor
    }
  }
#endif
