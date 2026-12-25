import SwiftUI

/// A flat colour block with a thick outline and a hard shadow.
struct BlockModifier: ViewModifier {
  let fill: Swatch
  var radius = Radius.large
  var hasShadow = true

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius)
    content
      .background {
        ZStack {
          if hasShadow {
            shape.fill(Palette.navy.color).offset(x: Stroke.shadow, y: Stroke.shadow)
          }
          shape.fill(fill.color)
          shape.strokeBorder(Palette.navy.color, lineWidth: Stroke.outline)
        }
      }
  }
}

extension View {
  func block(
    _ fill: Swatch, radius: CGFloat = Radius.large, hasShadow: Bool = true
  ) -> some View {
    modifier(BlockModifier(fill: fill, radius: radius, hasShadow: hasShadow))
  }
}
