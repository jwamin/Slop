import SwiftUI

/// Centres a menu, choosing a layout that fits the window and scrolling as a last resort.
struct MenuScaffold<Tall: View, Short: View>: View {
  /// The stacked layout; the argument is whether the window is short.
  @ViewBuilder let tall: (Bool) -> Tall
  /// The side-by-side layout for short windows.
  @ViewBuilder let short: (Bool) -> Short

  var body: some View {
    GeometryReader { proxy in
      let isCompact = proxy.size.height < Size.compactHeight
      ViewThatFits(in: .vertical) {
        tall(isCompact).padding(Space.x3)
        short(isCompact).padding(Space.x3)
        ScrollView {
          tall(isCompact).padding(Space.x3).frame(maxWidth: .infinity)
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
  }
}

/// A screen heading on its own colour block.
struct HeaderBlock: View {
  let title: LocalizedStringKey
  let fill: Swatch
  var text = Palette.navy
  var symbol: String?
  var role = TextRole.title

  var body: some View {
    HStack(spacing: Space.x2) {
      if let symbol {
        Image(systemName: symbol).accessibilityHidden(true)
      }
      Text(title).lineLimit(1).minimumScaleFactor(0.5)
    }
    .textRole(role)
    .foregroundStyle(text.color)
    .padding(.horizontal, Space.x3)
    .padding(.vertical, Space.x1)
    .block(fill)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }
}
