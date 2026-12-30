import SwiftUI

/// Flat poster of the island for the full-screen menus: sky, sun, sea and sand.
struct IslandBackdrop: View {
  var body: some View {
    Canvas { context, size in
      // Fractions of the screen; this is artwork, not layout.
      func band(from top: CGFloat, _ fill: Swatch) {
        let rect = CGRect(
          x: 0, y: size.height * top, width: size.width, height: size.height * (1 - top))
        context.fill(Path(rect), with: .color(fill.color))
      }
      band(from: 0, Palette.electric)
      let sun = min(size.width, size.height) * 0.28
      context.fill(
        Path(
          ellipseIn: CGRect(x: size.width - sun * 1.3, y: sun * 0.3, width: sun, height: sun)),
        with: .color(Palette.tangerine.color))
      band(from: 0.68, Palette.mint)
      band(from: 0.76, Palette.cream)
      band(from: 0.8, Palette.sunny)
    }
    .ignoresSafeArea()
    .accessibilityHidden(true)
  }
}
