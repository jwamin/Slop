#if !targetEnvironment(simulator)
  import FMCore
  import FMShaderTypes
  import Foundation
  import Metal

  /// Maps the resolved HDR image onto the output texture, bent by any explosions' shockwaves
  /// and held to the range of the process inks.
  final class ToneMapPass {
    /// Built once, on first use, for every renderer.
    private static let table = InkTable()

    private let pipeline: any MTLRenderPipelineState
    private let device: any MTLDevice
    private var inks: (any MTLTexture)?

    /// Starts building the ink table in the background; `prepare` waits for it if need be.
    init(device: any MTLDevice, pipelines: PipelineFactory, outputFormat: MTLPixelFormat) throws {
      self.device = device
      pipeline = try pipelines.makePipeline(
        vertex: "fmFullscreenVertex", fragment: "fmToneMapFragment",
        colorFormats: [outputFormat])
      DispatchQueue.global(qos: .userInitiated).async { _ = Self.table }
    }

    /// Uploads the ink table before the first frame.
    func prepare(residency: Residency) throws {
      guard inks == nil else { return }
      let table = Self.table
      let descriptor = MTLTextureDescriptor()
      descriptor.textureType = .type3D
      descriptor.pixelFormat = .rgba16Float
      (descriptor.width, descriptor.height, descriptor.depth) = (table.size, table.size, table.size)
      descriptor.usage = .shaderRead
      descriptor.storageMode = .shared
      guard let texture = device.makeTexture(descriptor: descriptor) else {
        throw RendererError.creationFailed("ink table")
      }
      texture.label = "ink table"
      let rowBytes = table.size * MemoryLayout<SIMD4<Float16>>.stride
      table.entries.withUnsafeBytes { bytes in
        guard let base = bytes.baseAddress else { return }
        texture.replace(
          region: MTLRegionMake3D(0, 0, 0, table.size, table.size, table.size), mipmapLevel: 0,
          slice: 0, withBytes: base, bytesPerRow: rowBytes,
          bytesPerImage: rowBytes * table.size)
      }
      residency.add(texture)
      residency.commit()
      inks = texture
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
      guard let inks else { throw RendererError.creationFailed("ink table") }
      context.arguments.setTexture(inks.gpuResourceID, index: FMTextureIndexAux)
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
