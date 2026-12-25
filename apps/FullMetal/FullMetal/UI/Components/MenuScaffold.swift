import FMCore
import SwiftUI

/// Centres a menu, choosing a layout that fits the window and scrolling as a last resort.
struct MenuScaffold<Tall: View, Short: View>: View {
  /// The selected button or control row, kept in view when scrolling.
  var focus: AnyHashable?
  /// The stacked layout.
  @ViewBuilder let tall: () -> Tall
  /// The side-by-side layout for short windows. Not used at accessibility text sizes.
  @ViewBuilder let short: () -> Short

  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    GeometryReader { proxy in
      Group {
        if typeSize.isAccessibilitySize {
          ViewThatFits(in: .vertical) {
            padded(tall())
            scrolling
          }
        } else {
          ViewThatFits(in: .vertical) {
            padded(tall())
            padded(short())
            scrolling
          }
        }
      }
      .frame(width: proxy.size.width, height: proxy.size.height)
    }
  }

  private func padded(_ content: some View) -> some View {
    content.padding(scaled(Space.x3))
  }

  private var scrolling: some View {
    ScrollViewReader { reader in
      ScrollView {
        padded(tall()).frame(maxWidth: .infinity)
      }
      .onAppear {
        if let focus { reader.scrollTo(focus) }
      }
      .onChange(of: focus) { _, new in
        if let new { reader.scrollTo(new) }
      }
    }
  }
}

/// A screen heading on its own colour block. It steps down a size, then wraps, to fit.
struct HeaderBlock: View {
  /// Already localised; see `AppScreen.heading`.
  let title: String
  let fill: Swatch
  var symbol: String?
  var role = TextRole.title
  /// One for a single word, which must shrink rather than break.
  var maximumLines = 2

  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    ViewThatFits(in: .horizontal) {
      label(role, lines: 1)
      label(role.smaller, lines: 1)
      label(role.smaller, lines: maximumLines)
    }
  }

  private func label(_ role: TextRole, lines: Int) -> some View {
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: scaled(Space.x1)))
      : AnyLayout(HStackLayout(spacing: scaled(Space.x2)))
    return layout {
      // Short windows have no room for a symbol stacked over large text.
      if let symbol, !(typeSize.isAccessibilitySize && scaled.isCompact) {
        Image(systemName: symbol).accessibilityHidden(true)
      }
      Text(title)
        .lineLimit(lines)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.5)
    }
    .textRole(role)
    .foregroundStyle(Palette.navy.color)
    .padding(.horizontal, scaled(Space.x3))
    .padding(.vertical, scaled(Space.x1))
    .block(fill)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }
}
