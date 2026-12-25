import FMCore
import SwiftUI

struct ConnectInputView: View {
  let devices: InputDevices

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
      HeaderBlock(
        title: AppScreen.connectInput.heading ?? "", fill: Palette.sunny,
        role: scaled.isCompact ? .heading : .title)
      DevicePanel(devices: devices)
      HintBlock(text: help)
        .frame(maxWidth: scaled(Size.menuWidth + Size.deviceCardWidth))
    }
  }

  private var help: LocalizedStringKey {
    #if os(macOS)
      "Pair in System Settings > Bluetooth, or plug in. We'll carry on when it's connected."
    #else
      "Pair in Settings > Bluetooth, or plug in. We'll carry on when it's connected. Touch can't aim or move."
    #endif
  }
}
