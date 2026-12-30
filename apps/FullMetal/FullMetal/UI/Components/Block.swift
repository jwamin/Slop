import SwiftUI

/// A flat colour block with a thick outline and a hard shadow.
struct BlockModifier: ViewModifier {
  let fill: Swatch
  var radius = Radius.large
  var hasShadow = true
  var outline = Stroke.outline

  @Environment(\.interfaceScale) private var scaled

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: scaled(radius))
    content
      .background {
        ZStack {
          if hasShadow {
            shape.fill(Palette.navy.color)
              .offset(x: scaled(Stroke.shadow), y: scaled(Stroke.shadow))
          }
          // The fill sits inside the outline colour, so no fill shows around the edge.
          shape.fill(Palette.navy.color)
          shape.inset(by: scaled(outline)).fill(fill.color)
        }
      }
  }
}

extension View {
  func block(
    _ fill: Swatch, radius: CGFloat = Radius.large, hasShadow: Bool = true,
    outline: CGFloat = Stroke.outline
  ) -> some View {
    modifier(BlockModifier(fill: fill, radius: radius, hasShadow: hasShadow, outline: outline))
  }
}
