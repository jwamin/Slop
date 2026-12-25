import SwiftUI

struct UnsupportedView: View {
  var body: some View {
    ZStack {
      IslandBackdrop()
      MenuScaffold { isCompact in
        content(isCompact: isCompact)
      } short: { isCompact in
        content(isCompact: isCompact)
      }
    }
  }

  private func content(isCompact: Bool) -> some View {
    VStack(spacing: isCompact ? Space.x2 : Space.x4) {
      RingMark().frame(width: Size.mark, height: Size.mark)
      HeaderBlock(
        title: "Can't run here", fill: Palette.tomato, symbol: "exclamationmark.triangle.fill",
        role: isCompact ? .heading : .title)
      Text("FullMetal needs Metal 4 graphics, which this device or simulator doesn't provide.")
        .textRole(.body)
        .multilineTextAlignment(.center)
        .foregroundStyle(Palette.navy.color)
        .padding(Space.x2)
        .block(Palette.cream)
        .frame(maxWidth: Size.menuWidth)
    }
  }
}
