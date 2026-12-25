#if !targetEnvironment(simulator)
  import FMCore
  import Metal

  /// Turns the scene at render size into the HDR image that is tone mapped to the output.
  ///
  /// The seam for MetalFX: it chooses the render size and jitter, and may produce a texture at
  /// output size.
  protocol FrameResolver: AnyObject {
    /// The size to draw the scene at. Called first in every frame, so it is also where an
    /// implementation learns the frame's settings.
    func renderSize(for outputSize: SIMD2<Int>, settings: RenderSettings) -> SIMD2<Int>

    /// The sample offset from the pixel centre; see `FMFrameUniforms.jitter`.
    func jitter(frameIndex: UInt32) -> SIMD2<Float>

    /// Called whenever the render targets are recreated, while the GPU is idle.
    func resize(renderSize: SIMD2<Int>, outputSize: SIMD2<Int>, residency: Residency) throws

    /// Encodes any resolving work and returns the texture to tone map.
    ///
    /// The implementation begins each of its encoders with the queue barriers it needs.
    func encode(
      _ context: FrameContext, into commandBuffer: any MTL4CommandBuffer
    ) throws -> any MTLTexture
  }

  /// Draws at output size without jitter and passes the scene colour through.
  final class NativeResolver: FrameResolver {
    func renderSize(for outputSize: SIMD2<Int>, settings: RenderSettings) -> SIMD2<Int> {
      outputSize
    }

    func jitter(frameIndex: UInt32) -> SIMD2<Float> { .zero }

    func resize(renderSize: SIMD2<Int>, outputSize: SIMD2<Int>, residency: Residency) {}

    func encode(
      _ context: FrameContext, into commandBuffer: any MTL4CommandBuffer
    ) -> any MTLTexture {
      context.targets.color
    }
  }
#endif
