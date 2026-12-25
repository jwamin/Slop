#if !targetEnvironment(simulator)
  import FMCore
  import Foundation
  import Metal
  import Testing
  import simd

  @testable import FMRender

  @Suite(.serialized)
  struct TemporalResolverTests {
    private static let width = 320
    private static let height = 180
    private static let temporal = RenderSettings()

    private func makeHarness() throws -> (RenderHarness, any MTLTexture) {
      let harness = try RenderHarness()
      #expect(harness.renderer.capabilities.temporalScaling)
      return (harness, try harness.makeOutput(width: Self.width, height: Self.height))
    }

    private func frame(
      yaw: Float = 0, epoch: UInt32 = 1, settings: RenderSettings = temporal
    ) -> RenderFrame {
      TestScene.makeFrame(
        yaw: yaw, snapshot: TestScene.makeSnapshot(epoch: epoch), settings: settings)
    }

    private func upscales(_ harness: RenderHarness) -> Bool {
      (harness.renderer.resolver as? TemporalResolver)?.isUpscaling == true
    }

    @Test func drawsSmallAndProducesTheOutputSize() throws {
      let (harness, output) = try makeHarness()
      try harness.renderer.render(frame(), into: output)
      #expect(harness.renderer.targets?.size == SIMD2(214, 121))
      #expect(upscales(harness))
      let upscaled = try #require((harness.renderer.resolver as? TemporalResolver)?.output)
      #expect(upscaled.width == Self.width && upscaled.height == Self.height)

      let larger = try harness.makeOutput(width: 640, height: 360)
      try harness.renderer.render(frame(), into: larger)
      #expect(harness.renderer.targets?.size == SIMD2(429, 241))
      #expect((harness.renderer.resolver as? TemporalResolver)?.output?.width == 640)

      try harness.renderer.render(frame(settings: RenderSettings(upscaling: .native)), into: larger)
      #expect(harness.renderer.targets?.size == SIMD2(640, 360))
      #expect(!upscales(harness))
      try harness.renderer.waitUntilIdle()
    }

    @Test func fallsBackToNativeWithoutTheScaler() throws {
      let (harness, output) = try makeHarness()
      let compiler = try harness.device.makeCompiler(descriptor: MTL4CompilerDescriptor())
      harness.renderer.resolver = TemporalResolver(
        device: harness.device, compiler: compiler,
        capabilities: RenderCapabilities(metal4: true))
      try harness.renderer.render(frame(), into: output)
      #expect(harness.renderer.targets?.size == SIMD2(Self.width, Self.height))
      #expect(!upscales(harness))
      #expect(harness.renderer.resolver.jitter(frameIndex: 1) == .zero)
      #expect(try harness.read(output, as: UInt32.self)[0.5, 0.5] & 0x00ff_0000 != 0)
    }

    /// A native picture at four times the size, averaged down in linear light.
    private func reference() throws -> [SIMD3<Float>] {
      let harness = try RenderHarness()
      let factor = 4
      let large = try harness.makeOutput(
        width: Self.width * factor, height: Self.height * factor)
      try harness.renderer.render(
        frame(settings: RenderSettings(upscaling: .native)), into: large)
      let image = try harness.read(large, as: UInt32.self)
      var result = [SIMD3<Float>](repeating: .zero, count: Self.width * Self.height)
      for y in 0..<image.height {
        for x in 0..<image.width {
          result[y / factor * Self.width + x / factor] +=
            linear(image.texels[y * image.width + x]) / Float(factor * factor)
        }
      }
      return result
    }

    private func linear(_ texel: UInt32) -> SIMD3<Float> {
      let value =
        SIMD3(
          Float(texel >> 16 & 0xff), Float(texel >> 8 & 0xff), Float(texel & 0xff)) / 255
      return SIMD3(pow(value.x, 2.2), pow(value.y, 2.2), pow(value.z, 2.2))
    }

    private func error(_ image: Image<UInt32>, _ truth: [SIMD3<Float>]) -> Float {
      let sum = zip(image.texels, truth).reduce(Float(0)) { sum, pair in
        sum + simd_length_squared(linear(pair.0) - pair.1)
      }
      return (sum / Float(truth.count * 3)).squareRoot()
    }

    /// A wrong jitter sign or motion scale keeps the picture from converging.
    @Test func aStillViewConvergesTowardsTheSupersampledPicture() throws {
      let truth = try reference()
      let (harness, output) = try makeHarness()
      try harness.renderer.render(frame(), into: output)
      let first = error(try harness.read(output, as: UInt32.self), truth)
      for _ in 0..<63 {
        try harness.renderer.render(frame(), into: output)
      }
      let converged = error(try harness.read(output, as: UInt32.self), truth)
      #expect(converged < first * 0.7, "first \(first), converged \(converged)")
      #expect(harness.renderer.gpuErrorDescription == nil)
    }

    /// Renders 32 frames of one view, then one of another, and returns that last picture.
    private func picture(
      after before: RenderFrame, then last: RenderFrame
    ) throws -> [UInt32] {
      let (harness, output) = try makeHarness()
      for _ in 0..<32 {
        try harness.renderer.render(before, into: output)
      }
      try harness.renderer.render(last, into: output)
      return try harness.read(output, as: UInt32.self).texels
    }

    @Test func aRestartDiscardsTheHistory() throws {
      let last = frame(yaw: 0.6, epoch: 2)
      let fromElsewhere = try picture(after: frame(), then: last)
      let fromSameView = try picture(after: frame(yaw: 0.6), then: last)
      #expect(fromElsewhere == fromSameView)
      // Without a restart the history does show, so the comparison above can fail.
      let carried = try picture(after: frame(), then: frame(yaw: 0.6))
      #expect(carried != (try picture(after: frame(yaw: 0.6), then: frame(yaw: 0.6))))
    }

    @Test func resizingAndSwitchingModeDiscardTheHistory() throws {
      let (harness, output) = try makeHarness()
      let larger = try harness.makeOutput(width: 400, height: 224)
      let native = frame(settings: RenderSettings(upscaling: .native))

      /// The picture of the 33rd frame, after `interruption` as the 32nd.
      func picture(_ interruption: (RenderHarness, any MTLTexture) throws -> Void) throws
        -> [UInt32]
      {
        let (harness, output) = try makeHarness()
        for _ in 0..<31 {
          try harness.renderer.render(frame(), into: output)
        }
        try interruption(harness, output)
        try harness.renderer.render(frame(), into: output)
        return try harness.read(output, as: UInt32.self).texels
      }
      for _ in 0..<32 {
        try harness.renderer.render(native, into: output)
      }
      try harness.renderer.render(frame(), into: output)
      let fresh = try harness.read(output, as: UInt32.self).texels

      let resized = try picture { harness, _ in
        try harness.renderer.render(frame(), into: larger)
      }
      let switched = try picture { harness, output in
        try harness.renderer.render(native, into: output)
      }
      let uninterrupted = try picture { harness, output in
        try harness.renderer.render(frame(), into: output)
      }
      #expect(resized == fresh)
      #expect(switched == fresh)
      #expect(uninterrupted != fresh)
    }

    @Test func manyFramesAcrossSizesAndModesRunWithoutGPUErrors() throws {
      let (harness, output) = try makeHarness()
      let larger = try harness.makeOutput(width: 384, height: 216)
      for index in 0..<300 {
        let settings = RenderSettings(
          upscaling: index / 50 % 3 == 2 ? .native : .temporal,
          renderScale: index < 200 ? 0.67 : 1)
        let frame = TestScene.makeFrame(
          yaw: Float(index) * 0.01, time: Double(index) / 60, settings: settings)
        try harness.renderer.render(frame, into: index / 70 % 2 == 1 ? larger : output)
      }
      try harness.renderer.waitUntilIdle()
      #expect(harness.renderer.frameCount == 300)
      #expect(harness.renderer.gpuErrorDescription == nil)
    }
  }
#endif
