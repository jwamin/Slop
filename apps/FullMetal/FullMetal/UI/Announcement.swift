import FMCore
import Foundation

/// What VoiceOver is told when something changes without the player touching the screen.
enum Announcement {
  /// The parts of the interface that are announced when they change.
  struct State: Equatable {
    let missing: [InputDeviceKind]
    let selected: String?
  }

  /// Everything that changed, as one message.
  static func message(from old: State, to new: State, devices: InputDevices) -> String? {
    var parts: [String] = []
    if old.missing != new.missing {
      parts.append(Self.devices(devices))
    }
    if old.selected != new.selected, let selected = new.selected {
      parts.append(selected)
    }
    return parts.isEmpty ? nil : parts.joined(separator: ". ")
  }

  static func devices(_ devices: InputDevices) -> String {
    if devices.isPlayable {
      return String(localized: "Controls connected")
    }
    let names = devices.missing.map(\.name).formatted(.list(type: .and))
    return String(localized: "Not connected: \(names)")
  }
}
