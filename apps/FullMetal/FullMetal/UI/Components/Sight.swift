import SwiftUI

/// The crosshair, turning into a cross-shaped hit marker after a hit.
///
/// Cream over a navy edge, so it shows on sand, sky and dark rooms alike.
struct Sight: View {
  let isHit: Bool

  var body: some View {
    ZStack {
      outlined(Circle().path(in: dotRect))
      if isHit {
        outlined(ticks, fill: Palette.tomato)
          .rotationEffect(.degrees(45))
      } else {
        outlined(ticks)
      }
    }
    .frame(width: Size.crosshair, height: Size.crosshair)
    .accessibilityHidden(true)
  }

  private var dotRect: CGRect {
    let side = Space.half
    let origin = (Size.crosshair - side) / 2
    return CGRect(x: origin, y: origin, width: side, height: side)
  }

  private var ticks: Path {
    let middle = Size.crosshair / 2
    let length = Space.x1
    var path = Path()
    for x in [0, Size.crosshair - length] {
      path.addRect(
        CGRect(x: x, y: middle - Stroke.outline / 2, width: length, height: Stroke.outline))
    }
    for y in [0, Size.crosshair - length] {
      path.addRect(
        CGRect(x: middle - Stroke.outline / 2, y: y, width: Stroke.outline, height: length))
    }
    return path
  }

  private func outlined(_ path: Path, fill: Swatch = Palette.cream) -> some View {
    ZStack {
      path.stroke(Palette.navy.color, lineWidth: Stroke.outline)
      path.fill(fill.color)
    }
  }
}

/// An arrow around the sight pointing towards the latest damage.
struct DamageArrow: View {
  /// 0 ahead, positive to the left, in radians.
  let angle: Float

  var body: some View {
    Image(systemName: "arrowtriangle.up.fill")
      .textRole(.title)
      .foregroundStyle(Palette.tomato.color)
      .padding(Space.x1)
      .block(Palette.cream, radius: Radius.large)
      .offset(y: -Size.damageRadius)
      // SwiftUI turns clockwise; the game's angle turns anticlockwise.
      .rotationEffect(.radians(-Double(angle)))
      .accessibilityHidden(true)
  }
}
