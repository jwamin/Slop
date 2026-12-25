import SwiftUI

/// The crosshair, turning into a cross-shaped hit marker after a hit.
///
/// Cream over a navy edge, so it shows on sand, sky and dark rooms alike.
struct Sight: View {
  let isHit: Bool

  @Environment(\.interfaceScale) private var scaled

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
    .frame(width: scaled(Size.crosshair), height: scaled(Size.crosshair))
    .accessibilityHidden(true)
  }

  private var dotRect: CGRect {
    let side = scaled(Space.half)
    let origin = (scaled(Size.crosshair) - side) / 2
    return CGRect(x: origin, y: origin, width: side, height: side)
  }

  private var ticks: Path {
    let middle = scaled(Size.crosshair) / 2
    let length = scaled(Space.x1)
    var path = Path()
    for x in [0, scaled(Size.crosshair) - length] {
      path.addRect(
        CGRect(
          x: x, y: middle - scaled(Stroke.outline) / 2, width: length,
          height: scaled(Stroke.outline)))
    }
    for y in [0, scaled(Size.crosshair) - length] {
      path.addRect(
        CGRect(
          x: middle - scaled(Stroke.outline) / 2, y: y, width: scaled(Stroke.outline),
          height: length))
    }
    return path
  }

  private func outlined(_ path: Path, fill: Swatch = Palette.cream) -> some View {
    ZStack {
      path.stroke(Palette.navy.color, lineWidth: scaled(Stroke.outline))
      path.fill(fill.color)
    }
  }
}

/// An arrow around the sight pointing towards the latest damage.
struct DamageArrow: View {
  /// 0 ahead, positive to the left, in radians.
  let angle: Float

  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    let place = Self.offset(angle: angle, radius: scaled(Size.damageRadius))
    // Only the arrow turns, so the block's shadow stays where every other shadow is.
    Image(systemName: "arrowtriangle.up.fill")
      .textRole(.heading)
      .foregroundStyle(Palette.navy.color)
      // SwiftUI turns clockwise; the game's angle turns anticlockwise.
      .rotationEffect(.radians(-Double(angle)))
      .frame(width: scaled(Size.target), height: scaled(Size.target))
      .block(Palette.tomato)
      .offset(place)
      .accessibilityHidden(true)
  }

  static func offset(angle: Float, radius: CGFloat) -> CGSize {
    CGSize(width: -sin(CGFloat(angle)) * radius, height: -cos(CGFloat(angle)) * radius)
  }
}
