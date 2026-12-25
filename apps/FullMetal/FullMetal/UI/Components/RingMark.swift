import SwiftUI

/// The FullMetal mark: the island's ring building seen as a gun sight.
///
/// Also the source artwork of the app icon.
struct RingMark: View {
  var ring = Palette.sunny
  var dot = Palette.tomato
  var edge = Palette.navy
  /// Drops the outline and shadow and widens the gaps, for icons of 32 pixels and under.
  var isSimplified = false

  var body: some View {
    Canvas { context, size in
      // Fractions of the mark's side; this is artwork, not layout.
      let side = min(size.width, size.height)
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      let radius = side * 0.33
      let width = side * 0.2
      let edgeWidth = isSimplified ? 0 : side * 0.035
      let gap = Angle.degrees(isSimplified ? 14 : 9)

      for quarter in 0..<4 {
        let start = Angle.degrees(Double(quarter) * 90 - 90) + gap
        var arc = Path()
        arc.addArc(
          center: center, radius: radius, startAngle: start,
          endAngle: start + .degrees(90) - gap * 2, clockwise: false)
        let body = arc.strokedPath(StrokeStyle(lineWidth: width))
        let shadow = body.offsetBy(dx: side * 0.025, dy: side * 0.035)
        if !isSimplified {
          context.fill(shadow, with: .color(edge.color))
        }
        context.fill(body, with: .color(ring.color))
        if !isSimplified {
          context.stroke(body, with: .color(edge.color), lineWidth: edgeWidth)
        }
      }

      let dotRadius = side * (isSimplified ? 0.14 : 0.095)
      let circle = Path(
        ellipseIn: CGRect(
          x: center.x - dotRadius, y: center.y - dotRadius,
          width: dotRadius * 2, height: dotRadius * 2))
      context.fill(circle, with: .color(dot.color))
      if !isSimplified {
        context.stroke(circle, with: .color(edge.color), lineWidth: edgeWidth)
      }
    }
    .aspectRatio(1, contentMode: .fit)
    .accessibilityHidden(true)
  }
}
