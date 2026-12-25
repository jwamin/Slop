import FMCore
import SwiftUI

struct UnsupportedView: View {
  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    ZStack {
      IslandBackdrop()
      MenuScaffold {
        content
      } short: {
        content
      }
    }
  }

  private var content: some View {
    VStack(spacing: scaled(scaled.isCompact ? Space.x2 : Space.x4)) {
      RingMark().frame(width: scaled(Size.mark), height: scaled(Size.mark))
      HeaderBlock(
        title: AppScreen.unsupported.heading ?? "", fill: Palette.tomato,
        symbol: "exclamationmark.triangle.fill",
        role: scaled.isCompact ? .heading : .title)
      HintBlock(text: reason)
        .frame(maxWidth: scaled(Size.menuWidth))
    }
  }

  private var reason: LocalizedStringKey {
    #if targetEnvironment(simulator)
      "FullMetal can't run in the Simulator. Try it on a real device."
    #else
      "FullMetal needs newer graphics than this device has."
    #endif
  }
}
