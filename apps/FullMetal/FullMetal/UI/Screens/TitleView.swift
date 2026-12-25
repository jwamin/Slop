import FMCore
import SwiftUI

struct TitleView: View {
  let devices: InputDevices
  let selection: MenuSelection
  let perform: (MenuAction) -> Void

  var body: some View {
    ZStack {
      IslandBackdrop()
      MenuScaffold { isCompact in
        VStack(spacing: isCompact ? Space.x2 : Space.x4) {
          RingMark().frame(width: Size.mark, height: Size.mark)
          header(isCompact: isCompact)
          menu
        }
      } short: { isCompact in
        HStack(spacing: Space.x6) {
          header(isCompact: isCompact)
          menu
        }
      }
    }
  }

  private func header(isCompact: Bool) -> some View {
    HeaderBlock(title: "FULLMETAL", fill: Palette.cream, role: isCompact ? .title : .hero)
  }

  private var menu: some View {
    VStack(spacing: Space.x2) {
      MenuList(screen: .title, devices: devices, selection: selection, perform: perform)
      SelectHint(scheme: devices.activeScheme)
        .padding(.horizontal, Space.x2)
        .padding(.vertical, Space.half)
        .block(Palette.cream, radius: Radius.small)
    }
  }
}
