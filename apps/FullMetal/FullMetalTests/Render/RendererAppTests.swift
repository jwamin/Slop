#if !targetEnvironment(simulator)
  import FMCore
  import FMRender
  import FMShaderTypes
  import Metal
  import Testing
  import simd

  /// Runs the renderer with the shaders Xcode compiled into the app.
  struct RendererAppTests {
    /// A triangle in front of the camera, using every pass.
    private func makeWorld() -> WorldData {
      let vertices = [SIMD3<Float>(-1, 0, -3), SIMD3(1, 0, -3), SIMD3(0, 3, -3)].map {
        FMVertex(position: $0, normal: SIMD3(0, 0, 1), uv: .zero)
      }
      let stone = FMMaterial(
        baseColor: SIMD4(0.6, 0.1, 0.1, 1), emissive: .zero, roughness: 0.8, metallic: 0, flags: 0)
      var glass = stone
      glass.baseColor.w = 0.3
      glass.flags = UInt32(FMMaterialFlagGlass)
      let level = LevelData(
        terrain: Heightfield(
          origin: .zero, cellSize: 1, columns: 2, rows: 2, heights: [0, 0, 0, 0]),
        waterLevel: -1, playerSpawn: SpawnPoint(position: .zero))
      let scene = SceneData(
        meshes: [MeshData(vertices: vertices, indices: [0, 1, 2])], materials: [stone, glass],
        staticInstances: [
          MeshInstance(mesh: 0, material: 0),
          MeshInstance(mesh: 0, material: 1, transform: simd_float4x4(translation: SIMD3(0, 0, 1))),
        ],
        sky: .clearDay, water: .gentleSurf)
      return WorldData(level: level, scene: scene)
    }

    @Test func rendersOffscreenWithTheAppShaders() throws {
      let device = try #require(MTLCreateSystemDefaultDevice())
      let library = try #require(device.makeDefaultLibrary())
      let renderer = try Renderer(
        resources: RendererResources(device: device, library: library, world: makeWorld()))
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: Renderer.outputPixelFormat, width: 64, height: 64, mipmapped: false)
      descriptor.usage = .renderTarget
      descriptor.storageMode = .shared
      let output = try #require(device.makeTexture(descriptor: descriptor))

      let camera = CameraPose(position: SIMD3(0, 1, 0))
      for index in 0..<10 {
        let frame = RenderFrame(
          snapshot: WorldSnapshot(), camera: camera, time: Double(index) / 60)
        try renderer.render(frame, into: output)
      }
      try renderer.waitUntilIdle()

      var pixel: UInt32 = 0
      output.getBytes(
        &pixel, bytesPerRow: 4, from: MTLRegionMake2D(32, 32, 1, 1), mipmapLevel: 0)
      let red = pixel >> 16 & 0xff
      let blue = pixel & 0xff
      #expect(red > blue)
    }
  }
#endif
