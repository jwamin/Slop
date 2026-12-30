import CoreGraphics
import simd

/// A colour defined as process inks, seen through the system's Generic CMYK profile.
///
/// Every colour of the game is authored as one of these. The conversion is relative
/// colorimetric, so bare paper is white, and it goes only from ink to screen: converting a
/// screen colour into ink and back dulls it far more than the inks themselves do.
public struct InkColor: Hashable, Sendable {
  /// Ink coverage, 0...100.
  public var cyan, magenta, yellow, black: Float

  public init(c cyan: Float, m magenta: Float, y yellow: Float, k black: Float) {
    self.cyan = cyan
    self.magenta = magenta
    self.yellow = yellow
    self.black = black
  }

  /// The colour in sRGB with its transfer curve applied, 0...1.
  public var srgb: SIMD3<Float> { converted(to: CGColorSpace.sRGB) }

  /// The colour in linear sRGB, as the renderer's colours are.
  public var linear: SIMD3<Float> { converted(to: CGColorSpace.linearSRGB) }

  private func converted(to name: CFString) -> SIMD3<Float> {
    let components = [cyan, magenta, yellow, black].map { CGFloat($0) / 100 } + [1]
    guard
      let inks = CGColorSpace(name: CGColorSpace.genericCMYK),
      let screen = CGColorSpace(name: name),
      let color = CGColor(colorSpace: inks, components: components),
      let result = color.converted(to: screen, intent: .relativeColorimetric, options: nil)?
        .components,
      result.count >= 3
    else { preconditionFailure("the system's Generic CMYK and sRGB profiles") }
    return simd_clamp(
      SIMD3(Float(result[0]), Float(result[1]), Float(result[2])), .zero, .one)
  }
}
