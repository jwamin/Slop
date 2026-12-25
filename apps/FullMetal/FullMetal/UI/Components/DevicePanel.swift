import FMCore
import Foundation
import SwiftUI

/// Shows both ways to play, and which parts are still missing.
///
/// The compact form is a single block, for short windows.
struct DevicePanel: View {
  let devices: InputDevices
  var isCompact = false

  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    if isCompact {
      compactList
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: scaled(Space.x2)) { choices }
        VStack(spacing: scaled(Space.x2)) { choices }
      }
    }
  }

  private var compactList: some View {
    VStack(alignment: .leading, spacing: scaled(Space.half)) {
      row(.gamepad)
      Text("or both:").textRole(.label)
      row(.keyboard)
      row(.mouse)
    }
    .foregroundStyle(Palette.navy.color)
    .padding(scaled(Space.x2))
    .block(Palette.cream)
  }

  private func row(_ kind: InputDeviceKind) -> some View {
    let isMissing = devices.missing.contains(kind)
    return Label(
      "\(kind.name): \(isMissing ? String(localized: "not connected") : String(localized: "connected"))",
      systemImage: isMissing ? "xmark.circle.fill" : "checkmark.circle.fill"
    )
    .textRole(.label)
    .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private var choices: some View {
    DeviceCard(kinds: [.gamepad], missing: devices.missing)
    Text("OR")
      .textRole(.label)
      .foregroundStyle(Palette.navy.color)
      .padding(.horizontal, scaled(Space.x1))
      .padding(.vertical, scaled(Space.half))
      .block(Palette.sunny, radius: Radius.small)
    DeviceCard(kinds: [.keyboard, .mouse], missing: devices.missing)
  }
}

private struct DeviceCard: View {
  let kinds: [InputDeviceKind]
  let missing: [InputDeviceKind]

  @ScaledMetric(relativeTo: .body) private var width = Size.deviceCardWidth
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    let layout =
      typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: scaled(Space.half)))
      : AnyLayout(HStackLayout(spacing: scaled(Space.x1)))
    VStack(alignment: .leading, spacing: scaled(Space.x1)) {
      ForEach(kinds, id: \.self) { kind in
        let isMissing = missing.contains(kind)
        layout {
          Image(systemName: kind.symbol)
            .textRole(.heading)
            .frame(minWidth: scaled(Space.x6))
            .accessibilityHidden(true)
          VStack(alignment: .leading) {
            Text(kind.name).textRole(.body)
            Label(
              isMissing ? "Not connected" : "Connected",
              systemImage: isMissing ? "xmark.circle.fill" : "checkmark.circle.fill"
            )
            .textRole(.label)
          }
          .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
      }
    }
    .foregroundStyle(Palette.navy.color)
    .padding(scaled(Space.x2))
    .frame(idealWidth: scaled(width), maxWidth: scaled(width))
    .frame(minHeight: scaled(Size.mark + Space.x3))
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
