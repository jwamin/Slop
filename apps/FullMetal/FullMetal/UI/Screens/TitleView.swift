import FMCore
import SwiftUI

struct TitleView: View {
  let devices: InputDevices
  let selection: MenuSelection
  let perform: (MenuAction) -> Void

  @Environment(\.interfaceScale) private var scaled
  @Environment(\.dynamicTypeSize) private var typeSize

  private var focus: AnyHashable? {
    if let row = selection.readingRow(on: .title, devices: devices) {
      return ControlRow(index: row)
    }
    return selection.selected(on: .title, devices: devices)
  }

  var body: some View {
    ZStack {
      IslandBackdrop()
      MenuScaffold(focus: focus) {
        VStack(spacing: scaled(scaled.isCompact ? Space.x2 : Space.x4)) {
          if !(typeSize.isAccessibilitySize && scaled.isCompact) {
            RingMark().frame(width: scaled(Size.mark), height: scaled(Size.mark))
          }
          header
          menu
          ControlsCard(scheme: devices.activeScheme)
        }
      } short: {
        HStack(spacing: scaled(Space.x4)) {
          VStack(spacing: scaled(Space.x2)) {
            header
            ControlsCard(scheme: devices.activeScheme)
          }
          menu
        }
      }
    }
  }

  private var header: some View {
    HeaderBlock(
      title: AppScreen.title.heading ?? "", fill: Palette.cream,
      role: scaled.isCompact ? .title : .hero,
      maximumLines: 1)
  }

  private var menu: some View {
    VStack(spacing: scaled(Space.x2)) {
      MenuList(screen: .title, devices: devices, selection: selection, perform: perform)
      HintBlock(text: devices.activeScheme.selectHint)
    }
  }
}
