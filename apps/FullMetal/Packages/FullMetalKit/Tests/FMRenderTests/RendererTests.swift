#if !targetEnvironment(simulator)
  import FMCore
  import FMShaderTypes
  import Foundation
  import Metal
  import QuartzCore
  import Testing
  import simd

  @testable import FMRender

  /// Renders 320 × 180 with pixels read at fractions of that size.
  @Suite(.serialized)
  struct RendererTests {
    private let harness: RenderHarness
    private let output: any MTLTexture

    // Where the test scene's parts appear.
    private let redBox = (u: 0.5, v: 0.5)
    private let sky = (u: 0.5, v: 0.05)
    private let weapon = (u: 0.66, v: 0.76)
    private let enemy = (u: 0.68, v: 0.55)

    init() throws {
      harness = try RenderHarness()
      output = try harness.makeOutput(width: 320, height: 180)
    }

    private func render(_ frame: RenderFrame) throws {
      try harness.renderer.render(frame, into: output)
    }

    private func pixel(_ image: Image<UInt32>, _ at: (u: Double, v: Double)) -> SIMD3<Int> {
      let value = image[at.u, at.v]
      return SIMD3(Int(value >> 16 & 0xff), Int(value >> 8 & 0xff), Int(value & 0xff))
    }

    @Test func nearerGeometryHidesFartherDrawnLater() throws {
      try render(TestScene.makeFrame())
      let image = try harness.read(output, as: UInt32.self)
      let center = pixel(image, redBox)
      #expect(center.x > 60 && center.x > 3 * center.z, "\(center)")
      // Beside the red box the blue one shows.
      let beside = pixel(image, (u: 0.61, v: 0.5))
      #expect(beside.z > 60 && beside.z > 2 * beside.x, "\(beside)")

      let depth = try harness.readDepth()
      // Reverse-Z with an infinite far plane: near / distance, and 0 for the sky.
      #expect(abs(depth[redBox.u, redBox.v] - 0.05 / 3.5) < 1e-5)
      #expect(depth[sky.u, sky.v] == 0)
    }

    @Test func imageIsNotBlackAndSkyIsBlue() throws {
      try render(TestScene.makeFrame())
      let image = try harness.read(output, as: UInt32.self)
      let lit = image.texels.count { $0 & 0x00ff_ffff != 0 }
      #expect(lit > image.texels.count * 9 / 10)
      // Clouds are near white, so look for blue between them along the top of the picture.
      let blueness = stride(from: 0.02, to: 1, by: 0.02).map { u in
        let color = pixel(image, (u: u, v: sky.v))
        return color.z - color.x
      }
      #expect(try #require(blueness.max()) > 30, "\(blueness)")
    }

    /// Two overlapping panes of glass merged into one mesh, and a foliage card seen from
    /// behind.
    private func makeMergedWorld(nearPaneFirst: Bool) throws -> WorldData {
      var world = TestScene.makeWorld()
      func quad(x: Float, z: Float, halfWidth: Float, facing: Float) -> [FMVertex] {
        [SIMD2<Float>(-1, -1), SIMD2(1, -1), SIMD2(1, 1), SIMD2(-1, 1)].map {
          FMVertex(
            position: SIMD3(x + $0.x * halfWidth * facing, 1.65 + $0.y * 0.5, z),
            normal: SIMD3(0, 0, facing), uv: .zero)
        }
      }
      let near: [UInt32] = [0, 1, 2, 0, 2, 3]
      let far = near.map { $0 + 4 }
      let glass = MeshData(
        vertices: quad(x: 0, z: -2, halfWidth: 0.4, facing: 1)
          + quad(x: 0, z: -3, halfWidth: 0.9, facing: 1),
        indices: nearPaneFirst ? near + far : far + near)
      let card = MeshData(
        vertices: quad(x: -2, z: -3, halfWidth: 0.5, facing: -1), indices: near)

      let materials = world.scene.materials
      let glassMaterial = try #require(
        materials.firstIndex { $0.flags == UInt32(FMMaterialFlagGlass) })
      let foliageMaterial = try #require(
        materials.firstIndex { $0.flags == UInt32(FMMaterialFlagFoliage) })
      let firstMesh = world.scene.meshes.count
      world.scene.meshes += [glass, card]
      world.scene.staticInstances = [
        MeshInstance(mesh: firstMesh, material: glassMaterial),
        MeshInstance(mesh: firstMesh + 1, material: foliageMaterial),
      ]
      world.scene.models = [:]
      return world
    }

    private func picture(of world: WorldData) throws -> Image<UInt32> {
      let harness = try RenderHarness(world: world)
      let output = try harness.makeOutput(width: 320, height: 180)
      try harness.renderer.render(TestScene.makeFrame(snapshot: WorldSnapshot()), into: output)
      return try harness.read(output, as: UInt32.self)
    }

    @Test func mergedGlassDoesNotDependOnTriangleOrder() throws {
      let first = try picture(of: makeMergedWorld(nearPaneFirst: true))
      let second = try picture(of: makeMergedWorld(nearPaneFirst: false))
      #expect(first.texels == second.texels)
      // The panes tint what is behind them.
      var bare = try makeMergedWorld(nearPaneFirst: true)
      bare.scene.staticInstances.removeFirst()
      #expect(pixel(first, redBox) != pixel(try picture(of: bare), redBox))
    }

    @Test func foliageShowsFromBehind() throws {
      let image = try picture(of: makeMergedWorld(nearPaneFirst: true))
      // The card is left of centre, where only it is green.
      let color = pixel(image, (u: 0.2, v: 0.5))
      #expect(color.y > color.x && color.y > color.z, "\(color)")
    }

    @Test func staticCameraHasNoMotion() throws {
      try render(TestScene.makeFrame(yaw: 0.4, pitch: -0.1))
      try render(TestScene.makeFrame(yaw: 0.4, pitch: -0.1, time: 0.1))
      let motion = try harness.readMotion()
      #expect(motion.texels.allSatisfy { simd_reduce_max(abs(SIMD2<Float>($0))) < 1e-5 })
    }

    @Test func turningLeftMovesTheWorldRightButNotTheWeapon() throws {
      try render(TestScene.makeFrame())
      try render(TestScene.makeFrame(yaw: 0.02))
      let motion = try harness.readMotion()
      // previousUV - currentUV: negative x for something that moved right.
      let fieldOfView = TestScene.makeFrame().camera.verticalFieldOfView
      let horizontalFocal = 1 / tan(fieldOfView / 2) / (320 / 180)
      let expected = -0.5 * horizontalFocal * tan(Float(0.02))
      #expect(abs(Float(motion[redBox.u, redBox.v].x) - expected) < 0.001)
      #expect(Float(motion[sky.u, sky.v].x) < -0.005)
      #expect(simd_reduce_max(abs(SIMD2<Float>(motion[weapon.u, weapon.v]))) < 1e-4)
    }

    @Test func walkingLeavesTheSkyStill() throws {
      try render(TestScene.makeFrame())
      try render(TestScene.makeFrame(position: TestScene.eye + SIMD3(0.2, 0, 0)))
      let motion = try harness.readMotion()
      #expect(simd_reduce_max(abs(SIMD2<Float>(motion[sky.u, sky.v]))) < 1e-5)
      #expect(Float(motion[redBox.u, redBox.v].x) > 0.01)
    }

    @Test func movingEnemyHasMotionUntilTheMatchRestarts() throws {
      try render(TestScene.makeFrame())
      try render(TestScene.makeFrame(snapshot: TestScene.makeSnapshot(enemyX: 1.9)))
      #expect(Float(try harness.readMotion()[enemy.u, enemy.v].x) < -0.005)

      try render(TestScene.makeFrame(snapshot: TestScene.makeSnapshot(enemyX: 2, epoch: 2)))
      #expect(Float(try harness.readMotion()[enemy.u, enemy.v].x) == 0)
    }

    @Test func targetsFollowTheOutputSize() throws {
      try render(TestScene.makeFrame())
      #expect(harness.renderer.targets?.size == SIMD2(320, 180))
      let larger = try harness.makeOutput(width: 400, height: 300)
      try harness.renderer.render(TestScene.makeFrame(), into: larger)
      #expect(harness.renderer.targets?.size == SIMD2(400, 300))
      #expect(try harness.read(larger, as: UInt32.self)[redBox.u, redBox.v] & 0x00ff_0000 != 0)
      try render(TestScene.makeFrame())
      #expect(harness.renderer.targets?.size == SIMD2(320, 180))
    }

    @Test func jitterAndRenderScaleLeaveMotionUnaffected() throws {
      harness.renderer.resolver = JitteringResolver()
      try render(TestScene.makeFrame())
      try render(TestScene.makeFrame())
      #expect(harness.renderer.targets?.size == SIMD2(160, 90))
      let motion = try harness.readMotion()
      #expect(motion.texels.allSatisfy { simd_reduce_max(abs(SIMD2<Float>($0))) < 1e-5 })
      #expect(try harness.read(output, as: UInt32.self)[redBox.u, redBox.v] & 0x00ff_0000 != 0)
    }

    @Test func threeHundredFramesRunWithoutGPUErrors() throws {
      let larger = try harness.makeOutput(width: 384, height: 216)
      for index in 0..<300 {
        var snapshot = TestScene.makeSnapshot(enemyX: Float(index % 30) * 0.1)
        // Enough enemies to outgrow the instance buffers part of the way through.
        if index > 100 {
          snapshot.enemies = (0..<min(index - 100, 60)).map {
            EnemyState(
              id: EntityID($0), position: SIMD3(Float($0 % 10) - 5, 0, -6 - Float($0 / 10)))
          }
        }
        let frame = TestScene.makeFrame(
          yaw: Float(index) * 0.01, snapshot: snapshot, time: Double(index) / 60)
        try harness.renderer.render(frame, into: index / 100 == 1 ? larger : output)
      }
      try harness.renderer.waitUntilIdle()
      #expect(harness.renderer.frameCount == 300)
      #expect(harness.renderer.gpuErrorDescription == nil)
    }

    @Test func drawsIntoLayerDrawables() throws {
      let layer = CAMetalLayer()
      harness.renderer.configure(layer)
      layer.drawableSize = CGSize(width: 320, height: 180)
      for index in 0..<10 {
        let drawable = try #require(layer.nextDrawable())
        try harness.renderer.draw(TestScene.makeFrame(time: Double(index) / 60), to: drawable)
      }
      try harness.renderer.waitUntilIdle()
      #expect(harness.renderer.gpuErrorDescription == nil)
    }

    @Test func rejectsAnUnusableTargetAndScene() throws {
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .rgba8Unorm, width: 8, height: 8, mipmapped: false)
      descriptor.usage = .renderTarget
      let wrong = try #require(harness.device.makeTexture(descriptor: descriptor))
      #expect(throws: RendererError.invalidTarget) {
        try harness.renderer.render(TestScene.makeFrame(), into: wrong)
      }

      var world = TestScene.makeWorld()
      world.scene.staticInstances.append(MeshInstance(mesh: 99, material: 0))
      #expect(throws: RendererError.invalidScene("mesh 99")) {
        try RenderHarness(world: world)
      }
    }

    /// Writes a picture for a person to look at when `FM_RENDER_PNG` names a file.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FM_RENDER_PNG"] != nil))
    func writesAPicture() throws {
      let path = try #require(ProcessInfo.processInfo.environment["FM_RENDER_PNG"])
      let large = try harness.makeOutput(width: 1280, height: 720)
      try harness.renderer.render(TestScene.makeFrame(pitch: 0.03), into: large)
      try writePNG(harness.read(large, as: UInt32.self), to: URL(filePath: path))
    }
  }

  /// Stands in for an upscaler: half size, with a jitter that changes every frame.
  private final class JitteringResolver: FrameResolver {
    func renderSize(for outputSize: SIMD2<Int>, settings: RenderSettings) -> SIMD2<Int> {
      outputSize / 2
    }

    func jitter(frameIndex: UInt32) -> SIMD2<Float> {
      frameIndex.isMultiple(of: 2) ? SIMD2(0.25, -0.25) : SIMD2(-0.25, 0.25)
    }

    func resize(renderSize: SIMD2<Int>, outputSize: SIMD2<Int>, residency: Residency) {}

    func encode(
      _ context: FrameContext, into commandBuffer: any MTL4CommandBuffer
    ) -> any MTLTexture {
      context.targets.color
    }
  }
#endif
