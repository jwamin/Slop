import FMCore
import Foundation
import SwiftUI

/// Shows both ways to play, and which parts are still missing.
///
/// The compact form is a single block, for short windows.
struct DevicePanel: View {
  let devices: InputDevices
  var isCompact = false

  var body: some View {
    if isCompact {
      compactList
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.x2) { choices }
        VStack(spacing: Space.x2) { choices }
      }
    }
  }

  private var compactList: some View {
    VStack(alignment: .leading, spacing: Space.half) {
      row(.gamepad)
      Text("OR, both of").textRole(.label)
      row(.keyboard)
      row(.mouse)
    }
    .foregroundStyle(Palette.navy.color)
    .padding(Space.x2)
    .block(Palette.cream)
  }

  private func row(_ kind: InputDeviceKind) -> some View {
    let isMissing = devices.missing.contains(kind)
    return Label(
      "\(kind.name): \(isMissing ? String(localized: "not connected") : String(localized: "connected"))",
      systemImage: isMissing ? "xmark.circle.fill" : "checkmark.circle.fill"
    )
    .textRole(.label)
  }

  @ViewBuilder private var choices: some View {
    DeviceCard(kinds: [.gamepad], missing: devices.missing)
    Text("OR")
      .textRole(.label)
      .foregroundStyle(Palette.navy.color)
      .padding(.horizontal, Space.x1)
      .padding(.vertical, Space.half)
      .block(Palette.sunny, radius: Radius.small)
    DeviceCard(kinds: [.keyboard, .mouse], missing: devices.missing)
  }
}

private struct DeviceCard: View {
  let kinds: [InputDeviceKind]
  let missing: [InputDeviceKind]

  var body: some View {
    VStack(alignment: .leading, spacing: Space.x1) {
      ForEach(kinds, id: \.self) { kind in
        let isMissing = missing.contains(kind)
        HStack(spacing: Space.x1) {
          Image(systemName: kind.symbol)
            .textRole(.heading)
            .frame(width: Space.x6)
            .accessibilityHidden(true)
          VStack(alignment: .leading) {
            Text(kind.name).textRole(.body)
            Label(
              isMissing ? "Not connected" : "Connected",
              systemImage: isMissing ? "xmark.circle.fill" : "checkmark.circle.fill"
            )
            .textRole(.label)
          }
          Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
      }
    }
    .foregroundStyle(Palette.navy.color)
    .padding(Space.x2)
    .frame(width: Size.deviceCardWidth)
    .frame(minHeight: Size.mark + Space.x3)
    .block(isComplete ? Palette.mint : Palette.cream)
  }

  private var isComplete: Bool {
    !kinds.contains { missing.contains($0) }
  }
}

extension InputDeviceKind {
  var name: String {
    switch self {
    case .gamepad: String(localized: "Controller")
    case .keyboard: String(localized: "Keyboard")
    case .mouse: String(localized: "Mouse or trackpad")
    }
  }

  var symbol: String {
    switch self {
    case .gamepad: "gamecontroller.fill"
    case .keyboard: "keyboard.fill"
    case .mouse: "computermouse.fill"
    }
  }
}
