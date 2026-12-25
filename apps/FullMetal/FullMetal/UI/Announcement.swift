import FMCore
import Foundation

/// What VoiceOver is told when something changes without the player touching the screen.
enum Announcement {
  /// The parts of the interface that are announced when they change.
  struct State: Equatable {
    let heading: String?
    let missing: [InputDeviceKind]
    let selected: String?
  }

  /// Everything that changed, as one message.
  static func message(from old: State, to new: State, devices: InputDevices) -> String? {
    var parts: [String] = []
    if old.missing != new.missing {
      parts.append(Self.devices(devices))
    }
    if old.heading != new.heading, let heading = new.heading {
      parts.append(heading)
    }
    if old.selected != new.selected, let selected = new.selected {
      parts.append(selected)
    }
    guard var message = parts.first else { return nil }
    for part in parts.dropFirst() {
      let ended = message.last.map { ".!?".contains($0) } ?? false
      message += (ended ? " " : ". ") + part
    }
    return message
  }

  static func devices(_ devices: InputDevices) -> String {
    if devices.isPlayable {
      return String(localized: "Controls connected")
    }
    let names = devices.missing.map(\.name).formatted(.list(type: .and))
    return String(localized: "Not connected: \(names)")
  }
}

extension AppScreen {
  /// The heading shown on the screen, also read by VoiceOver on arrival.
  var heading: String? {
    switch self {
    case .unsupported: String(localized: "Can't run here")
    case .connectInput: String(localized: "Connect your controls")
    case .title: "FULLMETAL"
    case .playing: nil
    case .paused: String(localized: "Paused")
    case .ended(won: true): String(localized: "Island saved!")
    case .ended(won: false): String(localized: "Overrun!")
    }
  }
}
