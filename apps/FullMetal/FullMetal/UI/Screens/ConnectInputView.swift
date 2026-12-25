import FMCore
import SwiftUI

struct ConnectInputView: View {
  let devices: InputDevices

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
      HeaderBlock(
        title: "Connect to play", fill: Palette.sunny, role: isCompact ? .heading : .title)
      DevicePanel(devices: devices)
      Text("Touch can't aim or move.")
        .textRole(.body)
        .foregroundStyle(Palette.navy.color)
        .padding(.horizontal, Space.x2)
        .padding(.vertical, Space.x1)
        .block(Palette.cream, radius: Radius.small)
    }
  }
}
