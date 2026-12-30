#if !targetEnvironment(simulator)
  import FMShaderTypes
  import Metal

  /// What a pass needs to encode one frame.
  struct FrameContext {
    let uniforms: FMFrameUniforms
    /// GPU address of the same `FMFrameUniforms`.
    let frameAddress: MTLGPUAddress
    let targets: FrameTargets
    let scene: SceneBuffers
    /// The static items in view.
    let staticItems: [DrawItem]
    /// The point lights in view, `uniforms.pointLightCount` of them.
    let lightsAddress: MTLGPUAddress
    /// This frame's `FMShockwaveList`.
    let shockwavesAddress: MTLGPUAddress
    let dynamicInstances: any MTLBuffer
    let dynamicItems: [DrawItem]
    /// True on the first frame, after a restart and after a resize.
    let resetHistory: Bool
    /// Orders work outside the queue's barriers, such as MetalFX's, against the passes.
    /// Every pass that writes a scene target updates it through `endScenePass`.
    let fence: any MTLFence
    /// Has the frame, geometry and environment buffers bound. Passes may rebind any index:
    /// Metal captures the table at each draw.
    let arguments: any MTL4ArgumentTable

    /// Binds the buffers every pass may rely on.
    func bindSceneBuffers() {
      arguments.setAddress(frameAddress, index: FMBufferIndexFrame)
      arguments.setAddress(scene.vertices.gpuAddress, index: FMBufferIndexVertices)
      arguments.setAddress(scene.materials.gpuAddress, index: FMBufferIndexMaterials)
      arguments.setAddress(lightsAddress, index: FMBufferIndexPointLights)
      arguments.setAddress(scene.water.gpuAddress, index: FMBufferIndexWater)
      arguments.setAddress(scene.terrain.gpuAddress, index: FMBufferIndexTerrain)
      arguments.setAddress(scene.heights.gpuAddress, index: FMBufferIndexHeights)
    }
  }

  /// A pass that draws over the opaque scene and sky, before the image is resolved.
  ///
  /// Metal 4 tracks no hazards: `encode` must begin each of its encoders with the queue
  /// barriers it needs, end those that write scene targets with `endScenePass`, and add what it allocates to the renderer's `Residency`.
  protocol RenderStage: AnyObject {
    /// Called whenever the render targets are recreated, while the GPU is idle.
    func resize(to size: SIMD2<Int>, residency: Residency) throws
    func encode(_ context: FrameContext, into commandBuffer: any MTL4CommandBuffer) throws
  }

  extension RenderStage {
    func resize(to size: SIMD2<Int>, residency: Residency) throws {}
  }
#endif
