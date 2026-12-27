import Foundation
import simd

/// A cube of colours that brings any sRGB colour into the ink range: what the renderer's last
/// pass looks every pixel up in.
///
/// It is indexed by sRGB with its transfer curve applied, red fastest, and holds colours with the
/// curve applied too: interpolating linear colour would turn an even ramp into jumps where a
/// channel nears zero.
public struct InkTable: Sendable {
  /// Entries along each side.
  public let size: Int
  /// `size³` colours with alpha 1.
  public let entries: [SIMD4<Float16>]

  public init(gamut: InkGamut = InkGamut(), size: Int = 33) {
    self.size = size
    var entries = [SIMD4<Float16>](repeating: .zero, count: size * size * size)
    entries.withUnsafeMutableBufferPointer { buffer in
      // Each slice of blue is written by one thread only.
      nonisolated(unsafe) let buffer = buffer
      DispatchQueue.concurrentPerform(iterations: size) { blue in
        for green in 0..<size {
          for red in 0..<size {
            let input = SIMD3(Float(red), Float(green), Float(blue)) / Float(size - 1)
            let color = gamut.mapped(input)
            buffer[(blue * size + green) * size + red] = SIMD4(
              Float16(color.x), Float16(color.y), Float16(color.z), 1)
          }
        }
      }
    }
    self.entries = entries
  }

  /// The colour for `srgb`, interpolated as the GPU's sampler does.
  public func color(at srgb: SIMD3<Float>) -> SIMD3<Float> {
    let position = simd_clamp(srgb, .zero, .one) * Float(size - 1)
    let low = SIMD3<Int>(position, rounding: .down)
    let high = SIMD3(
      min(low.x + 1, size - 1), min(low.y + 1, size - 1), min(low.z + 1, size - 1))
    let f = position - SIMD3<Float>(low)
    func entry(_ red: Int, _ green: Int, _ blue: Int) -> SIMD3<Float> {
      let value = entries[(blue * size + green) * size + red]
      return SIMD3(Float(value.x), Float(value.y), Float(value.z))
    }
    func row(_ green: Int, _ blue: Int) -> SIMD3<Float> {
      simd_mix(entry(low.x, green, blue), entry(high.x, green, blue), SIMD3(repeating: f.x))
    }
    func slice(_ blue: Int) -> SIMD3<Float> {
      simd_mix(row(low.y, blue), row(high.y, blue), SIMD3(repeating: f.y))
    }
    return simd_mix(slice(low.z), slice(high.z), SIMD3(repeating: f.z))
  }
}
