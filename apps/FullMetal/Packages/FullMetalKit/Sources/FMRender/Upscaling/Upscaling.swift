import FMCore
import simd

/// The sizes, sample offsets and overrides of temporal upscaling, separate from Metal so that
/// tests can check them.
enum Upscaling {
  /// The size to draw at for an output of `output`.
  ///
  /// `scale` is input over output per axis. `range` is the device's supported output-over-input
  /// scale, as in `RenderCapabilities.temporalScaleRange`.
  static func renderSize(
    output: SIMD2<Int>, scale: Float, range: ClosedRange<Float>
  ) -> SIMD2<Int> {
    let requested = scale.isFinite && scale > 0 ? scale : RenderSettings().renderScale
    let smallest = 1 / max(range.upperBound, 1)
    let largest = min(1 / max(range.lowerBound, 1), 1)
    let clamped = min(max(requested, smallest), largest)
    func axis(_ length: Int) -> Int {
      // Rounding must not take the size outside the range.
      let lowest = Int((Float(length) * smallest).rounded(.up))
      let highest = Int((Float(length) * largest).rounded(.down))
      let rounded = Int((Float(length) * clamped).rounded())
      return max(min(max(rounded, lowest), highest), 1)
    }
    return SIMD2(axis(output.x), axis(output.y))
  }

  /// How many sample offsets to cycle through: about eight for every output pixel.
  static func jitterPhaseCount(renderWidth: Int, outputWidth: Int) -> Int {
    let ratio = Float(outputWidth) / Float(max(renderWidth, 1))
    return max(8, Int((8 * ratio * ratio).rounded(.up)))
  }

  /// The sample offset from the pixel centre for one frame, from the Halton (2, 3) sequence,
  /// within -0.5...0.5 per axis.
  static func jitter(frameIndex: UInt32, phaseCount: Int) -> SIMD2<Float> {
    let index = Int(frameIndex) % max(phaseCount, 1) + 1
    return SIMD2(halton(index, base: 2), halton(index, base: 3)) - 0.5
  }

  private static func halton(_ index: Int, base: Int) -> Float {
    var fraction: Float = 1
    var result: Float = 0
    var remaining = index
    while remaining > 0 {
      fraction /= Float(base)
      result += fraction * Float(remaining % base)
      remaining /= base
    }
    return result
  }

  /// The debug toggle: `-FMUpscaling native|temporal` as launch arguments, or else
  /// `FM_UPSCALING` in the environment. `nil` leaves each frame's settings in charge.
  static func modeOverride(
    arguments: [String], environment: [String: String]
  ) -> UpscalingMode? {
    var value = environment["FM_UPSCALING"]
    if let flag = arguments.firstIndex(of: "-FMUpscaling"), flag + 1 < arguments.count {
      value = arguments[flag + 1]
    }
    return switch value {
    case "native": .native
    case "temporal": .temporal
    default: nil
    }
  }
}
