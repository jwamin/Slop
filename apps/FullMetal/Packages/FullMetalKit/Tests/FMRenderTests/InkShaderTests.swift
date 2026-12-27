#if !targetEnvironment(simulator)
  import FMCore
  import Foundation
  import Testing
  import simd

  @testable import FMRender

  @Suite(.serialized)
  struct InkShaderTests {
    /// The last pass must leave no pixel outside the range of the inks.
    @Test func everyRenderedPixelIsWithinTheInkRange() throws {
      let gamut = InkGamut()
      for (harness, frame) in [
        (try RenderHarness(), TestScene.makeFrame()),
        (try RenderHarness(world: BeachScene.makeWorld()), BeachScene.makeFrame(time: 1)),
      ] {
        let output = try harness.makeOutput(width: 320, height: 180)
        try harness.renderer.render(frame, into: output)
        let image = try harness.read(output, as: UInt32.self)
        var worst = (distance: Float(0), color: SIMD3<Float>.zero)
        for value in Set(image.texels) {
          let color =
            SIMD3(Float(value >> 16 & 0xFF), Float(value >> 8 & 0xFF), Float(value & 0xFF)) / 255
          let distance = simd_distance(
            InkGamut.oklab(InkGamut.linear(color)),
            InkGamut.oklab(InkGamut.linear(gamut.mapped(color))))
          if distance > worst.distance { worst = (distance, color) }
        }
        #expect(worst.distance < 0.025, "\(worst.color * 255) is \(worst.distance) outside")
      }
    }

    /// The shaders' colour constants are written out, so check each against its inks.
    @Test func shaderColorsMatchTheirInks() throws {
      var root = URL(filePath: #filePath)
      for _ in 0..<5 { root.deleteLastPathComponent() }
      let source = try String(
        contentsOf: root.appending(path: "FullMetal/Shaders/FMCommon.h"), encoding: .utf8)
      let pattern =
        /constant float3 (fmInk\w+) = float3\(([\d.]+), ([\d.]+), ([\d.]+)\); +\/\/ ink (\d+) (\d+) (\d+) (\d+)/
      let matches = source.matches(of: pattern)
      #expect(matches.count == source.matches(of: /constant float3 fmInk/).count)
      #expect(!matches.isEmpty)
      for match in matches {
        let (_, name, red, green, blue, c, m, y, k) = match.output
        let written = SIMD3(Float(red) ?? -1, Float(green) ?? -1, Float(blue) ?? -1)
        let ink = InkColor(
          c: Float(c) ?? -1, m: Float(m) ?? -1, y: Float(y) ?? -1, k: Float(k) ?? -1)
        #expect(simd_distance(written, ink.linear) < 0.001, "\(name): \(ink.linear)")
      }
    }
  }
#endif
