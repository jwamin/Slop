import FMCore
import SwiftUI

/// The design system's values. See `DESIGN.md`. Views use these and nothing else.
nonisolated enum Palette {
  static let navy = Swatch(InkColor(c: 100, m: 90, y: 30, k: 55))
  static let cream = Swatch(InkColor(c: 0, m: 3, y: 18, k: 0))
  static let sunny = Swatch(InkColor(c: 0, m: 16, y: 100, k: 0))
  static let tomato = Swatch(InkColor(c: 0, m: 80, y: 80, k: 0))
  static let electric = Swatch(InkColor(c: 90, m: 40, y: 0, k: 0))
  static let mint = Swatch(InkColor(c: 52, m: 0, y: 40, k: 0))
  static let tangerine = Swatch(InkColor(c: 0, m: 55, y: 100, k: 0))
}

/// An sRGB colour that keeps its components, so contrast can be tested.
nonisolated struct Swatch: Equatable {
  let red: Double
  let green: Double
  let blue: Double

  init(_ ink: InkColor) {
    let srgb = ink.srgb
    red = Double(srgb.x)
    green = Double(srgb.y)
    blue = Double(srgb.z)
  }

  /// A colour from outside the palette, for backdrops and greys in tests.
  init(_ hex: UInt32) {
    red = Double((hex >> 16) & 0xFF) / 255
    green = Double((hex >> 8) & 0xFF) / 255
    blue = Double(hex & 0xFF) / 255
  }

  var color: Color {
    Color(.sRGB, red: red, green: green, blue: blue)
  }

  /// WCAG contrast ratio between two opaque colours, 1...21.
  func contrast(with other: Swatch) -> Double {
    let lighter = max(luminance, other.luminance)
    let darker = min(luminance, other.luminance)
    return (lighter + 0.05) / (darker + 0.05)
  }

  private var luminance: Double {
    func linear(_ value: Double) -> Double {
      value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }
}

/// One scale for the whole interface, from the window's size. Apply it to every length:
/// `scaled(Space.x2)`.
nonisolated struct InterfaceScale: Equatable {
  var factor: CGFloat = 1
  /// Short windows use the compact layout.
  var isCompact = false

  init() {}

  /// Height sets the scale; width limits it, so tall narrow windows do not overflow.
  init(window: CGSize) {
    let fit = min(window.height / Size.referenceHeight, window.width / Size.referenceWidth)
    factor = min(max(fit, 1), Size.maximumScale)
    isCompact = window.height < Size.compactHeight
  }

  func callAsFunction(_ length: CGFloat) -> CGFloat {
    length * factor
  }
}

extension EnvironmentValues {
  @Entry var interfaceScale = InterfaceScale()
}

/// Spacing: an 8 point unit and its multiples.
nonisolated enum Space {
  static let half: CGFloat = 4
  static let x1: CGFloat = 8
  static let x2: CGFloat = 16
  static let x3: CGFloat = 24
  static let x4: CGFloat = 32
  static let x6: CGFloat = 48
}

nonisolated enum Radius {
  static let small: CGFloat = 8
  static let large: CGFloat = 24
}

nonisolated enum Stroke {
  static let outline: CGFloat = 3
  /// Marks the selection at accessibility text sizes, where the arrows are dropped.
  static let heavy: CGFloat = 6
  /// Offset of the hard (unblurred) drop shadow.
  static let shadow: CGFloat = 6
}

nonisolated enum Size {
  /// Minimum height of anything that can be tapped or clicked.
  static let target: CGFloat = 48
  static let menuWidth: CGFloat = 320
  static let deviceCardWidth: CGFloat = 240
  static let meterWidth: CGFloat = 128
  static let meterWidthCompact: CGFloat = 96
  static let meterHeight: CGFloat = 16
  static let crosshair: CGFloat = 32
  static let damageRadius: CGFloat = 96
  static let mark: CGFloat = 96
  /// Containers shorter than this use the compact layout.
  static let compactHeight: CGFloat = 500
  /// The window that the sizes are drawn for. Larger windows scale the interface up.
  static let referenceHeight: CGFloat = 800
  static let referenceWidth: CGFloat = 600
  static let maximumScale: CGFloat = 2
}

nonisolated enum Opacity {
  /// Over the frozen game while paused or ended.
  static let scrim = 0.6
}

/// The five text sizes. All rounded and heavy except `body`.
enum TextRole: CaseIterable {
  case hero
  case title
  case heading
  case body
  case label

  /// The next size down, for headings that do not fit.
  var smaller: TextRole {
    switch self {
    case .hero: .title
    case .title: .heading
    case .heading, .body: .body
    case .label: .label
    }
  }

  var size: CGFloat {
    switch self {
    case .hero: 72
    case .title: 44
    case .heading: 28
    case .body: 17
    case .label: 15
    }
  }

  var weight: Font.Weight {
    switch self {
    case .hero, .title: .black
    case .heading: .heavy
    case .body: .medium
    case .label: .bold
    }
  }

  var relativeStyle: Font.TextStyle {
    switch self {
    case .hero: .largeTitle
    case .title: .title
    case .heading: .title2
    case .body: .body
    case .label: .subheadline
    }
  }
}

nonisolated enum Motion {
  /// Selection and screen changes. Skipped with Reduce Motion.
  static let quick = 0.15
  static let selectedScale: CGFloat = 1.05
  /// How long the hit marker stays.
  static let hitMarker: Float = 0.2
  /// How long the damage direction fades out over.
  static let damage: Float = 1
}

nonisolated enum HUDLimit {
  /// Health at or below this fraction is shown as low.
  static let lowHealth: Float = 0.3
}
