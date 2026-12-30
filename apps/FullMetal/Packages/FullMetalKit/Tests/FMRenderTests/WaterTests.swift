#if !targetEnvironment(simulator)
  import FMCore
  import FMShaderTypes
  import Foundation
  import Metal
  import QuartzCore
  import Testing
  import simd

  @testable import FMRender

  @Suite(.serialized)
  struct WaterTests {
    private static let width = 320
    private static let height = 180

    /// Evaluates the shaders' own water height at many places and times.
    private func waterHeights(
      at samples: [SIMD4<Float>], water parameters: FMWaterParameters = .gentleSurf,
      of expression: String = "fmWaterHeight(sample.xy, sample.z, sample.w, 1.0, water)"
    ) throws -> (
      heights: [Float], lowest: Float, highest: Float
    ) {
      let kernel = """
        kernel void fmTestWaterHeight(
            uint index [[thread_position_in_grid]],
            const device float4 *samples [[buffer(0)]],
            device float *results [[buffer(1)]],
            constant FMWaterParameters &water [[buffer(2)]],
            device float *bounds [[buffer(3)]]) {
          float4 sample = samples[index];
          results[index] = \(expression);
          bounds[0] = fmWaterMinimum(water);
          bounds[1] = fmWaterMaximum(water);
        }
        """
      let device = try #require(MTLCreateSystemDefaultDevice())
      let library = try ShaderSources.makeLibrary(device: device, extra: kernel)
      let function = try #require(library.makeFunction(name: "fmTestWaterHeight"))
      let pipeline = try device.makeComputePipelineState(function: function)
      let queue = try #require(device.makeCommandQueue())
      let commands = try #require(queue.makeCommandBuffer())
      let encoder = try #require(commands.makeComputeCommandEncoder())

      let inputLength = samples.count * MemoryLayout<SIMD4<Float>>.stride
      let input = try #require(
        samples.withUnsafeBytes {
          device.makeBuffer(bytes: $0.baseAddress!, length: inputLength)
        })
      let results = try #require(device.makeBuffer(length: samples.count * 4))
      let bounds = try #require(device.makeBuffer(length: 8))
      var water = parameters
      encoder.setComputePipelineState(pipeline)
      encoder.setBuffer(input, offset: 0, index: 0)
      encoder.setBuffer(results, offset: 0, index: 1)
      encoder.setBytes(&water, length: MemoryLayout<FMWaterParameters>.stride, index: 2)
      encoder.setBuffer(bounds, offset: 0, index: 3)
      encoder.dispatchThreads(
        MTLSize(width: samples.count, height: 1, depth: 1),
        threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
      encoder.endEncoding()
      commands.commit()
      commands.waitUntilCompleted()

      let heights = results.contents().bindMemory(to: Float.self, capacity: samples.count)
      let limits = bounds.contents().bindMemory(to: Float.self, capacity: 2)
      return (
        Array(UnsafeBufferPointer(start: heights, count: samples.count)), limits[0], limits[1]
      )
    }

    @Test func waveHeightIsDeterministicAndBounded() throws {
      // x, z, time and still depth, from dry land out to deep water.
      let samples: [SIMD4<Float>] = (0..<4096).map { index in
        let x: Float = Float(index % 64) * 1.7 - 50
        let z: Float = Float(index / 64) * 1.3 - 40
        let time: Float = Float(index % 37) * 0.29
        let depth: Float = Float(index % 11) * 0.3 - 0.6
        return SIMD4(x, z, time, depth)
      }
      let first = try waterHeights(at: samples)
      let second = try waterHeights(at: samples)
      #expect(first.heights == second.heights)
      #expect(first.heights.allSatisfy { $0 >= first.lowest - 1e-5 && $0 <= first.highest + 1e-5 })
      #expect(first.highest > 0 && first.highest < 0.5 && first.lowest > -0.5)
      // It is not flat, and it moves.
      #expect(first.heights.max()! - first.heights.min()! > 0.2)
      let later = try waterHeights(at: samples.map { $0 + SIMD4(0, 0, 0.7, 0) })
      #expect(later.heights != first.heights)
    }

    /// Round an island each crest closes on the wave's centre, from every side alike.
    @Test func radialWavesRollInFromEverySide() throws {
      var water = FMWaterParameters.gentleSurf
      water.center = SIMD2(10, 20)
      water.radial = 1
      let wave = water.waves.0
      let middle = water.center + wave.direction * 20
      let later: Float = 0.6
      // A crest at distance 100 from the centre, and 0.6 s on where it should have moved to.
      let samples: [SIMD4<Float>] = (0..<8).flatMap { side in
        let angle = Float(side) / 8 * 2 * .pi
        let out = SIMD2(cos(angle), sin(angle))
        let now = middle + out * 100
        let then = middle + out * (100 - wave.speed * later)
        return [SIMD4(now.x, now.y, 1, 0), SIMD4(then.x, then.y, 1 + later, 0)]
      }
      // The phase alone, without the noise that bends the crests.
      let phases = try waterHeights(
        at: samples, water: water,
        of: "fmWavePhase(sample.xy, sample.z, 0, water, FMSeaNoise {})"
      ).heights
      for side in 0..<8 {
        #expect(abs(phases[side * 2] - phases[side * 2 + 1]) < 1e-3)
        #expect(abs(phases[side * 2] - phases[0]) < 1e-3)
      }
    }

    /// The world position of each pixel, from the depth buffer.
    private func positions(_ depth: Image<Float>, camera: CameraPose) -> [SIMD3<Float>?] {
      let focal = 1 / tan(camera.verticalFieldOfView / 2)
      let aspect = Float(depth.width) / Float(depth.height)
      let rotation = simd_float4x4(yaw: camera.yaw) * simd_float4x4(pitch: camera.pitch)
      return depth.texels.indices.map { index in
        let value = depth.texels[index]
        guard value > 0 else { return nil }
        let x = (Float(index % depth.width) + 0.5) / Float(depth.width) * 2 - 1
        let y = 1 - (Float(index / depth.width) + 0.5) / Float(depth.height) * 2
        let inView = SIMD3(x * aspect / focal, y / focal, -1) * (camera.nearPlane / value)
        let offset = rotation * SIMD4(inView, 0)
        return camera.position + SIMD3(offset.x, offset.y, offset.z)
      }
    }

    @Test func waterMeetsTheShoreWithoutGaps() throws {
      let harness = try RenderHarness(world: BeachScene.makeWorld())
      let output = try harness.makeOutput(width: Self.width, height: Self.height)
      let terrain = BeachScene.makeTerrain()
      for time in [0.0, 1.1, 2.3, 3.4] {
        // Steep enough that the horizon is out of the picture.
        let frame = BeachScene.makeFrame(time: time, pitch: -0.65)
        try harness.renderer.render(frame, into: output)
        let depth = try harness.readDepth()
        var wet = 0
        var dry = 0
        var wrong = 0
        for position in positions(depth, camera: frame.camera) {
          // The camera looks down far enough that every pixel is ground or water.
          guard let position else {
            wrong += 1
            continue
          }
          let ground = terrain.height(x: position.x, z: position.z)
          if ground < -0.3 {
            // Deeper than any trough: the surface, never the bed.
            wet += 1
            if abs(position.y) > 0.26 { wrong += 1 }
          } else if ground > 0.26 {
            // Higher than any crest: the sand.
            dry += 1
            if abs(position.y - ground) > 0.02 { wrong += 1 }
          } else if position.y < ground - 0.02 || position.y > max(ground, 0.25) + 0.02 {
            wrong += 1
          }
        }
        #expect(wrong == 0, "time \(time)")
        #expect(wet > 2_000 && dry > 2_000, "wet \(wet) dry \(dry)")
      }
    }

    /// Where a camera of `size` pixels sees a world point, in UV.
    private func project(_ point: SIMD3<Float>, _ camera: CameraPose) -> SIMD2<Float> {
      let cameraToWorld =
        simd_float4x4(translation: camera.position) * simd_float4x4(yaw: camera.yaw)
        * simd_float4x4(pitch: camera.pitch)
      let projection = simd_float4x4.reverseZPerspective(
        verticalFieldOfView: camera.verticalFieldOfView,
        aspectRatio: Float(Self.width) / Float(Self.height), near: camera.nearPlane)
      let clip = projection * cameraToWorld.inverse * SIMD4(point, 1)
      return SIMD2(clip.x, -clip.y) / clip.w * 0.5 + 0.5
    }

    /// Renders two frames of the beach and compares the second one's motion vectors, over open
    /// water, with the reprojection of each point from the surface height it had before.
    private func checkSeaMotion(from: CameraPose, to: CameraPose) throws {
      let harness = try RenderHarness(world: BeachScene.makeWorld())
      let output = try harness.makeOutput(width: Self.width, height: Self.height)
      let terrain = BeachScene.makeTerrain()
      let times = (before: 1.0, now: 1.25)
      for (camera, time) in [(from, times.before), (to, times.now)] {
        try harness.renderer.render(
          RenderFrame(snapshot: WorldSnapshot(epoch: 1), camera: camera, time: time),
          into: output)
      }
      let motion = try harness.readMotion()
      let depth = try harness.readDepth()

      // Nearby water deeper than any trough, where the open waves are at full strength.
      let seen = positions(depth, camera: to).enumerated().compactMap { index, position in
        position.flatMap { point -> (index: Int, point: SIMD3<Float>)? in
          let ground = terrain.height(x: point.x, z: point.z)
          return ground < -0.3 && simd_distance(point, to.position) < 30 ? (index, point) : nil
        }
      }
      #expect(seen.count > 2_000)
      func samples(at time: Double) -> [SIMD4<Float>] {
        seen.map { _, point in
          SIMD4(point.x, point.z, Float(time), -terrain.height(x: point.x, z: point.z))
        }
      }
      let now = try waterHeights(at: samples(at: times.now)).heights
      let before = try waterHeights(at: samples(at: times.before)).heights

      var worst: Float = 0
      var heightShare: Float = 0
      for (sample, pixel) in seen.enumerated() {
        let point = pixel.point
        let earlier = SIMD3(point.x, point.y + before[sample] - now[sample], point.z)
        let expected = project(earlier, from) - project(point, to)
        let actual = SIMD2<Float>(motion.texels[pixel.index])
        worst = max(worst, simd_reduce_max(abs(actual - expected)))
        // What the motion would be if the sea stood still.
        let still = project(point, from) - project(point, to)
        heightShare = max(heightShare, simd_length(expected - still))
      }
      // Within a sixth of a pixel. The water shader takes the slow noise linearly from one
      // point per ray, so its heights differ very slightly from the ones computed here.
      #expect(worst < 5e-4, "worst \(worst)")
      // The heave is large enough for the comparison to mean something.
      #expect(heightShare > 2e-3, "height share \(heightShare)")
    }

    @Test func waterMovesOnlyAsTimePasses() throws {
      let harness = try RenderHarness(world: BeachScene.makeWorld())
      let output = try harness.makeOutput(width: Self.width, height: Self.height)
      func motion(after time: Double) throws -> Image<SIMD2<Float16>> {
        try harness.renderer.render(BeachScene.makeFrame(time: time), into: output)
        return try harness.readMotion()
      }
      _ = try motion(after: 1)
      let paused = try motion(after: 1)
      #expect(paused.texels.allSatisfy { simd_reduce_max(abs(SIMD2<Float>($0))) < 1e-5 })

      // None on the dry sand at the bottom of the picture, whatever the time.
      let moving = try motion(after: 1.25)
      #expect(simd_reduce_max(abs(SIMD2<Float>(moving[0.5, 0.9]))) < 1e-5)

      let camera = BeachScene.makeFrame(time: 0).camera
      try checkSeaMotion(from: camera, to: camera)
    }

    @Test func waterMotionFollowsAMovingCamera() throws {
      let from = BeachScene.makeFrame(time: 0).camera
      let to = BeachScene.makeFrame(
        time: 0, pitch: -0.42, yaw: 0.04, position: BeachScene.eye + SIMD3(0.2, 0.05, -0.15)
      ).camera
      try checkSeaMotion(from: from, to: to)
    }

    @Test func manyFramesOfSurfRunWithoutGPUErrors() throws {
      let harness = try RenderHarness(world: BeachScene.makeWorld())
      let output = try harness.makeOutput(width: Self.width, height: Self.height)
      for index in 0..<200 {
        try harness.renderer.render(
          BeachScene.makeFrame(
            time: Double(index) / 20, pitch: -0.2, yaw: Float(index) * 0.05,
            // Down to wading height over the water.
            position: SIMD3(0, index < 100 ? 3 : 1.35, index < 100 ? 0 : -9)),
          into: output)
      }
      try harness.renderer.waitUntilIdle()
      #expect(harness.renderer.gpuErrorDescription == nil)
    }

    @Test func rejectsADrawableOfAnotherFormat() throws {
      let harness = try RenderHarness()
      let layer = CAMetalLayer()
      harness.renderer.configure(layer)
      layer.pixelFormat = .bgra8Unorm
      layer.drawableSize = CGSize(width: 64, height: 64)
      let drawable = try #require(layer.nextDrawable())
      #expect(throws: RendererError.invalidTarget) {
        try harness.renderer.draw(TestScene.makeFrame(), to: drawable)
      }
    }

    @Test func aFailedFrameDoesNotLoseTheResetAfterAResize() throws {
      let harness = try RenderHarness()
      let probe = ProbeStage()
      harness.renderer.stages.append(probe)
      let small = try harness.makeOutput(width: 64, height: 64)
      let large = try harness.makeOutput(width: 128, height: 64)
      try harness.renderer.render(TestScene.makeFrame(), into: small)
      try harness.renderer.render(TestScene.makeFrame(), into: small)
      #expect(probe.resets == [true, false])

      probe.fails = true
      #expect(throws: RendererError.creationFailed("probe")) {
        try harness.renderer.render(TestScene.makeFrame(), into: large)
      }
      probe.fails = false
      try harness.renderer.render(TestScene.makeFrame(), into: large)
      try harness.renderer.render(TestScene.makeFrame(), into: large)
      #expect(probe.resets == [true, false, true, false])
      try harness.renderer.waitUntilIdle()
    }

    /// Writes beach pictures for a person to look at when `FM_RENDER_PNG_DIR` names a folder.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["FM_RENDER_PNG_DIR"] != nil))
    func writesBeachPictures() throws {
      let path = try #require(ProcessInfo.processInfo.environment["FM_RENDER_PNG_DIR"])
      let harness = try RenderHarness(world: BeachScene.makeWorld())
      let output = try harness.makeOutput(width: 1280, height: 720)
      for (index, time) in [0.0, 1.4, 2.8].enumerated() {
        try harness.renderer.render(
          BeachScene.makeFrame(time: time, pitch: -0.2), into: output)
        try writePNG(
          harness.read(output, as: UInt32.self),
          to: URL(filePath: path).appending(path: "beach-\(index).png"))
      }
    }
  }

  /// Records what each committed or abandoned frame was told, and can fail a frame.
  private final class ProbeStage: RenderStage {
    var fails = false
    private(set) var resets: [Bool] = []

    func encode(_ context: FrameContext, into commandBuffer: any MTL4CommandBuffer) throws {
      if fails { throw RendererError.creationFailed("probe") }
      resets.append(context.resetHistory)
    }
  }
#endif
