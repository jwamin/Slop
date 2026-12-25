import FMCore
import SwiftUI

/// The display over the running game. Never takes touches or clicks.
struct HUDView: View {
  let state: HUDState

  var body: some View {
    let readout = HUDReadout(state)
    ZStack {
      Sight(isHit: readout.showsHit)
      if readout.damageStrength > 0 {
        DamageArrow(angle: state.damageAngle)
          .opacity(readout.damageStrength)
      }
      VStack {
        waveBlock(readout)
        Spacer()
        HStack(alignment: .bottom) {
          healthBlock(readout)
          Spacer()
          ammoBlock(readout)
        }
      }
      .padding(Space.x3)
    }
    .foregroundStyle(Palette.navy.color)
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .allowsHitTesting(false)
  }

  private func waveBlock(_ readout: HUDReadout) -> some View {
    HStack(spacing: Space.x2) {
      Text(readout.wave)
      Label(readout.enemies, systemImage: "target")
    }
    .textRole(.label)
    .padding(.horizontal, Space.x2)
    .padding(.vertical, Space.x1)
    .block(Palette.cream, radius: Radius.small)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(readout.wave), enemies \(readout.enemies)")
  }

  private func healthBlock(_ readout: HUDReadout) -> some View {
    VStack(alignment: .leading, spacing: Space.half) {
      Label(
        readout.isHealthLow ? "LOW HEALTH" : "HEALTH",
        systemImage: readout.isHealthLow ? "exclamationmark.triangle.fill" : "heart.fill"
      )
      .textRole(.label)
      Text(readout.health).textRole(.title).monospacedDigit()
      Meter(value: readout.healthFraction, fill: Palette.electric)
    }
    .padding(Space.x2)
    .block(readout.isHealthLow ? Palette.tomato : Palette.cream)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(readout.isHealthLow ? "Health low" : "Health")
    .accessibilityValue(readout.health)
  }

  private func ammoBlock(_ readout: HUDReadout) -> some View {
    VStack(alignment: .trailing, spacing: Space.half) {
      Text(readout.reloadProgress == nil ? "AMMO" : "RELOADING").textRole(.label)
      HStack(alignment: .firstTextBaseline, spacing: Space.half) {
        Text(readout.ammo).textRole(.title)
        Text("/ \(readout.magazine)").textRole(.heading)
      }
      .monospacedDigit()
      Meter(
        value: readout.reloadProgress
          ?? Double(max(state.ammo, 0)) / Double(max(state.magazineSize, 1)),
        fill: Palette.tangerine)
    }
    .padding(Space.x2)
    .block(readout.reloadProgress == nil ? Palette.cream : Palette.sunny)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(readout.reloadProgress == nil ? "Ammo" : "Reloading")
    .accessibilityValue("\(readout.ammo) of \(readout.magazine)")
  }
}

/// A chunky bar.
private struct Meter: View {
  let value: Double
  let fill: Swatch

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Radius.small)
    ZStack(alignment: .leading) {
      shape.fill(Palette.cream.color)
      Rectangle()
        .fill(fill.color)
        .frame(width: Size.meterWidth * min(max(value, 0), 1))
    }
    .frame(width: Size.meterWidth, height: Size.meterHeight)
    .clipShape(shape)
    .overlay { shape.strokeBorder(Palette.navy.color, lineWidth: Stroke.outline) }
    .accessibilityHidden(true)
  }
}
