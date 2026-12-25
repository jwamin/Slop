import FMCore
import Foundation

/// What VoiceOver is told when something changes without the player touching the screen.
enum Announcement {
  static func devices(_ devices: InputDevices) -> String {
    if devices.isPlayable {
      return String(localized: "Controls connected")
    }
    let names = devices.missing.map(\.name).formatted(.list(type: .and))
    return String(localized: "Not connected: \(names)")
  }
}
