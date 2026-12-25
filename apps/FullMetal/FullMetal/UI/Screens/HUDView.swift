import FMCore
import SwiftUI

/// The display over the running game. Never takes touches or clicks.
struct HUDView: View {
  let state: HUDState

  @Environment(\.interfaceScale) private var scaled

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
      .padding(scaled(scaled.isCompact ? Space.x2 : Space.x3))
    }
    .foregroundStyle(Palette.navy.color)
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .allowsHitTesting(false)
  }

  private var valueRole: TextRole {
    scaled.isCompact ? .heading : .title
  }

  private var blockPadding: CGFloat {
    scaled(scaled.isCompact ? Space.x1 : Space.x2)
  }

  private func waveBlock(_ readout: HUDReadout) -> some View {
    HStack(spacing: scaled(Space.x2)) {
      Text(readout.wave)
      Label(readout.enemies, systemImage: "target")
    }
    .textRole(.body)
    .padding(.horizontal, scaled(Space.x2))
    .padding(.vertical, scaled(scaled.isCompact ? Space.half : Space.x1))
    .block(Palette.cream, radius: Radius.small)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(readout.wave), enemies \(readout.enemies)")
  }

  private func healthBlock(_ readout: HUDReadout) -> some View {
    VStack(alignment: .leading, spacing: scaled(Space.half)) {
      Label(
        readout.isHealthLow ? "LOW HEALTH" : "HEALTH",
        systemImage: readout.isHealthLow ? "exclamationmark.triangle.fill" : "heart.fill"
      )
      .textRole(.label)
      Text(readout.health).textRole(valueRole).monospacedDigit()
      Meter(value: readout.healthFraction)
    }
    .padding(blockPadding)
    .block(readout.isHealthLow ? Palette.tomato : Palette.cream)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(readout.isHealthLow ? "Health low" : "Health")
    .accessibilityValue(readout.health)
  }

  private func ammoBlock(_ readout: HUDReadout) -> some View {
    VStack(alignment: .trailing, spacing: scaled(Space.half)) {
      Group {
        if readout.isEmpty {
          Label("RELOAD", systemImage: "exclamationmark.triangle.fill")
        } else {
          Text(readout.reloadProgress == nil ? "AMMO" : "RELOADING")
        }
      }
      .textRole(.label)
      HStack(alignment: .firstTextBaseline, spacing: scaled(Space.half)) {
        Text(readout.ammo).textRole(valueRole)
        Text("/ \(readout.magazine)").textRole(scaled.isCompact ? .body : .heading)
      }
      .monospacedDigit()
      Meter(
        value: readout.reloadProgress
          ?? Double(max(state.ammo, 0)) / Double(max(state.magazineSize, 1)))
    }
    .padding(blockPadding)
    .block(
      readout.isEmpty
        ? Palette.tomato : readout.reloadProgress == nil ? Palette.cream : Palette.sunny
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      readout.isEmpty ? "Empty, reload" : readout.reloadProgress == nil ? "Ammo" : "Reloading"
    )
    .accessibilityValue("\(readout.ammo) of \(readout.magazine)")
  }
}

/// A chunky bar.
private struct Meter: View {
  let value: Double

  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: scaled(Radius.small))
    let width = scaled(scaled.isCompact ? Size.meterWidthCompact : Size.meterWidth)
    let height = scaled(scaled.isCompact ? Space.x1 + Space.half : Size.meterHeight)
    ZStack(alignment: .leading) {
      shape.fill(Palette.cream.color)
      Rectangle()
        .fill(Palette.electric.color)
        .frame(width: width * min(max(value, 0), 1))
    }
    .frame(width: width, height: height)
    .clipShape(shape)
    .overlay { shape.strokeBorder(Palette.navy.color, lineWidth: scaled(Stroke.outline)) }
    .accessibilityHidden(true)
  }
}
