#if !targetEnvironment(simulator)
  import FMCore
  import FMShaderTypes
  import Metal
  import Testing
  import simd

  @testable import FMRender

  @Suite(.serialized)
  struct ShockwaveRenderTests {
    private static let width = 320
    private static let height = 180
    private static let native = RenderSettings(upscaling: .native)

    /// Draws an enemy at `position`, then the frame `age` seconds after it left.
    private func picture(
      blastAt positions: [SIMD3<Float>], age: Double, activity: EnemyActivity = .dying,
      settings: RenderSettings = native
    ) throws -> (Image<UInt32>, Image<Float>) {
      let harness = try RenderHarness()
      let output = try harness.makeOutput(width: Self.width, height: Self.height)
      let snapshots = [
        blastSnapshot(positions, activity: activity), blastSnapshot([]), blastSnapshot([]),
      ]
      for (snapshot, time) in zip(snapshots, [0, 0.001, 0.001 + age]) {
        try harness.renderer.render(
          TestScene.makeFrame(snapshot: snapshot, time: time, settings: settings), into: output)
      }
      return (try harness.read(output, as: UInt32.self), try harness.readDepth())
    }

    @Test func aBlastBendsOnlyWhatIsBehindItAndNearIt() throws {
      // Between the red box, 3.5 m away, and the blue one. By now only the wave is left.
      let center = SIMD3<Float>(0, TestScene.eye.y - Explosions.cellHeight, -7)
      let (bent, depth) = try picture(blastAt: [center], age: 0.4)
      let (still, _) = try picture(blastAt: [center], age: 0.4, activity: .chasing)

      let focal = Float(Self.height) / 2 / tan(65 * Float.pi / 180 / 2)
      var changed = 0
      var changedInFront = 0
      var changedFarAway = 0
      for y in 0..<Self.height {
        for x in 0..<Self.width {
          let index = y * Self.width + x
          guard bent.texels[index] != still.texels[index] else { continue }
          changed += 1
          if 0.05 / depth.texels[index] < 4.5 { changedInFront += 1 }
          let offset = SIMD2(Float(x - Self.width / 2), Float(y - Self.height / 2))
          // 3.3 m round the blast, seen from 7 m.
          if simd_length(offset) > focal * 3.3 / 6.2 { changedFarAway += 1 }
        }
      }
      #expect(changed > 500, "\(changed)")
      #expect(changedInFront == 0, "\(changedInFront)")
      #expect(changedFarAway == 0, "\(changedFarAway)")
    }

    @Test(arguments: [false, true])
    func theOverloadStartsWithoutAFlash(reducesMotion: Bool) throws {
      let harness = try RenderHarness()
      let output = try harness.makeOutput(width: Self.width, height: Self.height)
      let settings = RenderSettings(upscaling: .native, reducesMotion: reducesMotion)
      // The body of the test scene's enemy, after `time` seconds of dying.
      func color(_ time: Float) throws -> SIMD3<Int> {
        let snapshot = blastSnapshot([SIMD3(1.8, 0, -5.5)], activityTime: time)
        try harness.renderer.render(
          TestScene.makeFrame(snapshot: snapshot, settings: settings), into: output)
        let value = try harness.read(output, as: UInt32.self)[0.68, 0.55]
        return SIMD3(Int(value >> 16 & 0xff), Int(value >> 8 & 0xff), Int(value & 0xff))
      }
      let before = try color(0.899)
      let after = try color(0.901)
      let change = after &- before
      #expect(abs(change.x) <= 12 && abs(change.y) <= 12 && abs(change.z) <= 12, "\(change)")
      // It does glow by the end.
      let end = try color(1)
      #expect(end.x > before.x + 20, "\(before) \(end)")
    }

    @Test func aBlastBehindTheWeaponLeavesItAlone() throws {
      // The camera is close to the shell, where the bend comes nearest the eye.
      let center = SIMD3<Float>(0.6, 0, -2.2)
      let (bent, depth) = try picture(blastAt: [center], age: 0.3)
      let (still, _) = try picture(blastAt: [center], age: 0.3, activity: .chasing)
      // The light has not quite gone; the weapon is compared where it covers its neighbours too.
      var weapon = 0
      var moved = 0
      for y in 1..<(Self.height - 1) {
        for x in 1..<(Self.width - 1) {
          let near = [-Self.width, -1, 0, 1, Self.width].allSatisfy {
            0.05 / depth.texels[y * Self.width + x + $0] < 1
          }
          guard near else { continue }
          weapon += 1
          let a = bent.texels[y * Self.width + x]
          let b = still.texels[y * Self.width + x]
          let difference = [0, 8, 16].map { abs(Int(a >> $0 & 0xff) - Int(b >> $0 & 0xff)) }
          if difference.max() ?? 0 > 6 { moved += 1 }
        }
      }
      #expect(weapon > 200, "\(weapon)")
      #expect(moved == 0, "\(moved) of \(weapon)")
    }

    @Test func noLiveBlastGivesAnIdenticalImage() throws {
      let (never, _) = try picture(blastAt: [SIMD3(0, 0, -7)], age: 2, activity: .chasing)
      let (over, _) = try picture(blastAt: [SIMD3(0, 0, -7)], age: 2)
      #expect(never.texels == over.texels)
      // A shockwave far out of view is in the list but changes nothing.
      let (behind, _) = try picture(blastAt: [SIMD3(0, 0, 40)], age: 0.4)
      let (quiet, _) = try picture(blastAt: [SIMD3(0, 0, 40)], age: 0.4, activity: .chasing)
      #expect(behind.texels == quiet.texels)
    }

    @Test(arguments: [1, 8], [UpscalingMode.native, .temporal])
    func blastsDrawWithoutGPUErrors(count: Int, upscaling: UpscalingMode) throws {
      let harness = try RenderHarness()
      let output = try harness.makeOutput(width: Self.width, height: Self.height)
      let positions = (0..<count).map { SIMD3<Float>(Float($0) * 0.8 - 2, 0, -3 - Float($0)) }
      let settings = RenderSettings(upscaling: upscaling)
      for index in 0..<50 {
        let snapshot = blastSnapshot(index < 3 ? positions : [])
        try harness.renderer.render(
          TestScene.makeFrame(snapshot: snapshot, time: Double(index) / 40, settings: settings),
          into: output)
      }
      try harness.renderer.waitUntilIdle()
      #expect(harness.renderer.gpuErrorDescription == nil)
    }

    /// Asks the tone map's own function how far it bends each point of the picture, as a
    /// fraction of its height, with the camera at the origin and only sky around.
    private func bends(waves: [FMShockwave]) throws -> [Float] {
      let kernel = """
        kernel void fmTestBends(uint2 id [[thread_position_in_grid]],
            constant FMFrameUniforms &frame [[buffer(0)]],
            constant FMShockwaveList &list [[buffer(1)]],
            device float *bends [[buffer(2)]],
            depth2d<float> depth [[texture(0)]]) {
          float2 uv = (float2(id) + 0.5) / 64.0;
          float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
          FMBlastSample blast = fmBlastSample(ndc, uv, frame, list, depth);
          float aspect = frame.outputSize.x / frame.outputSize.y;
          bends[id.y * 64 + id.x] = length(blast.offset * float2(aspect, 1.0));
        }
        """
      let device = try #require(MTLCreateSystemDefaultDevice())
      let library = try ShaderSources.makeLibrary(device: device, extra: kernel)
      let pipeline = try device.makeComputePipelineState(
        function: try #require(library.makeFunction(name: "fmTestBends")))

      var frame = FMFrameUniforms()
      frame.view = matrix_identity_float4x4
      frame.projection = simd_float4x4.reverseZPerspective(
        verticalFieldOfView: 1.1, aspectRatio: 16 / 9, near: 0.05)
      frame.renderSize = SIMD2(64, 64)
      frame.outputSize = SIMD2(1600, 900)
      var list = FMShockwaveList()
      list.count = UInt32(waves.count)
      withUnsafeMutableBytes(of: &list.waves) { bytes in
        waves.withUnsafeBytes { bytes.copyMemory(from: $0) }
      }

      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: .depth32Float, width: 64, height: 64, mipmapped: false)
      descriptor.usage = [.renderTarget, .shaderRead]
      descriptor.storageMode = .private
      let depth = try #require(device.makeTexture(descriptor: descriptor))
      let queue = try #require(device.makeCommandQueue())
      let commands = try #require(queue.makeCommandBuffer())
      let pass = MTLRenderPassDescriptor()
      pass.depthAttachment.texture = depth
      pass.depthAttachment.loadAction = .clear
      pass.depthAttachment.clearDepth = 0
      pass.depthAttachment.storeAction = .store
      try #require(commands.makeRenderCommandEncoder(descriptor: pass)).endEncoding()

      let results = try #require(
        device.makeBuffer(length: 64 * 64 * 4, options: .storageModeShared))
      let encoder = try #require(commands.makeComputeCommandEncoder())
      encoder.setComputePipelineState(pipeline)
      encoder.setBytes(&frame, length: MemoryLayout<FMFrameUniforms>.stride, index: 0)
      encoder.setBytes(&list, length: MemoryLayout<FMShockwaveList>.stride, index: 1)
      encoder.setBuffer(results, offset: 0, index: 2)
      encoder.setTexture(depth, index: 0)
      encoder.dispatchThreads(
        MTLSize(width: 64, height: 64, depth: 1),
        threadsPerThreadgroup: MTLSize(width: 8, height: 8, depth: 1))
      encoder.endEncoding()
      commands.commit()
      commands.waitUntilCompleted()
      let pointer = results.contents().bindMemory(to: Float.self, capacity: 64 * 64)
      return Array(UnsafeBufferPointer(start: pointer, count: 64 * 64))
    }

    @Test func theTotalBendIsCapped() throws {
      // From outside, from inside and from the shell itself, eight on top of one another.
      for distance: Float in [0.3, 1.5, 2.5, 4, 8] {
        let wave = FMShockwave(
          center: SIMD3(0.4, 0, -distance), radius: 2.5, width: 0.6, strength: 1)
        let all = try bends(waves: Array(repeating: wave, count: 8))
        #expect(all.allSatisfy { $0 <= 0.0551 }, "\(distance): \(all.max() ?? 0)")
        let one = try bends(waves: [wave])
        #expect((one.max() ?? 0) > 0.001, "\(distance)")
      }
    }
  }
#endif
