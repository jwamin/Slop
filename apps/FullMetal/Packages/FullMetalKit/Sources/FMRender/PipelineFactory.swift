#if !targetEnvironment(simulator)
  import Metal

  /// Compiles render pipelines with `MTL4Compiler` from the app's library.
  struct PipelineFactory {
    enum Blending {
      case opaque
      /// Source-over alpha.
      case alpha
      /// Weighted blended transparency: attachment 0 adds, attachment 1 multiplies by one
      /// minus the source.
      case accumulateTransparency
    }

    private let compiler: any MTL4Compiler
    private let library: any MTLLibrary

    init(device: any MTLDevice, library: any MTLLibrary) throws {
      compiler = try device.makeCompiler(descriptor: MTL4CompilerDescriptor())
      self.library = library
    }

    func makePipeline(
      vertex: String, fragment: String, colorFormats: [MTLPixelFormat],
      blending: Blending = .opaque
    ) throws -> any MTLRenderPipelineState {
      let descriptor = MTL4RenderPipelineDescriptor()
      descriptor.label = fragment
      descriptor.vertexFunctionDescriptor = try function(vertex)
      descriptor.fragmentFunctionDescriptor = try function(fragment)
      for (index, format) in colorFormats.enumerated() {
        let attachment = descriptor.colorAttachments[index]
        attachment?.pixelFormat = format
        switch blending {
        case .opaque:
          continue
        case .alpha:
          attachment?.sourceRGBBlendFactor = .sourceAlpha
          attachment?.destinationRGBBlendFactor = .oneMinusSourceAlpha
          attachment?.sourceAlphaBlendFactor = .one
          attachment?.destinationAlphaBlendFactor = .oneMinusSourceAlpha
        case .accumulateTransparency:
          attachment?.sourceRGBBlendFactor = index == 0 ? .one : .zero
          attachment?.destinationRGBBlendFactor = index == 0 ? .one : .oneMinusSourceColor
          attachment?.sourceAlphaBlendFactor = index == 0 ? .one : .zero
          attachment?.destinationAlphaBlendFactor = index == 0 ? .one : .oneMinusSourceAlpha
        }
        attachment?.blendingState = .enabled
      }
      return try compiler.makeRenderPipelineState(descriptor: descriptor)
    }

    private func function(_ name: String) throws -> MTL4LibraryFunctionDescriptor {
      // The compiler's own error for a missing function does not name it.
      guard library.functionNames.contains(name) else {
        throw RendererError.creationFailed("shader function \(name)")
      }
      let descriptor = MTL4LibraryFunctionDescriptor()
      descriptor.name = name
      descriptor.library = library
      return descriptor
    }
  }
#endif
