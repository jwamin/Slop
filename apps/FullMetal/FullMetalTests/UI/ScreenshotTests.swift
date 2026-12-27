import FMCore
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers

@testable import FullMetal

/// Renders every screen at phone, tablet and desktop sizes.
///
/// With `FM_SCREENSHOTS` set, the images and the app icon are also written to the temporary
/// directory. That is how the icon PNGs in the asset catalog are exported.
@MainActor
struct ScreenshotTests {
  private static let sizes: [(name: String, size: CGSize)] = [
    ("iphone", CGSize(width: 852, height: 393)),
    ("iphone-small", CGSize(width: 667, height: 375)),
    ("ipad-landscape", CGSize(width: 1180, height: 820)),
    ("ipad-portrait", CGSize(width: 820, height: 1180)),
    ("ipad-narrow", CGSize(width: 375, height: 1024)),
    ("mac", CGSize(width: 1280, height: 800)),
    ("desktop-large", CGSize(width: 2560, height: 1440)),
  ]

  private var shouldWrite: Bool {
    ProcessInfo.processInfo.environment["FM_SCREENSHOTS"] != nil
  }

  private var output: URL {
    URL.temporaryDirectory.appending(path: "fm-screenshots")
  }

  @Test func rendersEveryScreen() throws {
    let pad = InputDevices(hasGamepad: true)
    let hud = HUDState(health: 72, ammo: 9, magazineSize: 12, wave: 2, enemiesRemaining: 4)
    let hurt = HUDState(
      health: 18, ammo: 0, magazineSize: 12, reloadProgress: 0.6, wave: 3, enemiesRemaining: 1,
      secondsSinceHit: 0.05, secondsSinceDamaged: 0.1, damageAngle: .pi / 2)
    let empty = HUDState(health: 55, ammo: 0, magazineSize: 12, enemiesRemaining: 3)
    let screens: [(String, AppScreen, InputDevices, HUDState, Swatch)] = [
      ("title", .title, pad, hud, Palette.navy),
      ("connect", .connectInput, InputDevices(hasKeyboard: true), hud, Palette.navy),
      // Stand-ins for sand, sky and a dark interior, outside the palette on purpose.
      ("hud-sand", .playing, pad, hud, Swatch(0xE8D3A2)),
      ("hud-sky", .playing, pad, hurt, Swatch(0x9FD3F5)),
      ("hud-dark", .playing, pad, hurt, Swatch(0x0B0D10)),
      ("hud-empty", .playing, pad, empty, Swatch(0xE8D3A2)),
      ("paused", .paused, pad, hud, Swatch(0xE8D3A2)),
      ("paused-missing", .paused, InputDevices(hasKeyboard: true), hud, Swatch(0xE8D3A2)),
      ("won", .ended(won: true), pad, hud, Swatch(0x9FD3F5)),
      ("lost-missing", .ended(won: false), InputDevices(), hud, Swatch(0x0B0D10)),
      ("unsupported", .unsupported, InputDevices(), hud, Palette.navy),
    ]
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    for (name, screen, devices, state, backdrop) in screens {
      for (sizeName, size) in Self.sizes {
        let view = ZStack {
          backdrop.color
          GameOverlayView(
            screen: screen, devices: devices, hud: state, selection: .constant(MenuSelection()),
            perform: { _ in })
        }
        .frame(width: size.width, height: size.height)
        let image = try #require(render(view, scale: 1))
        #expect(image.width == Int(size.width))
        if shouldWrite {
          try write(image, to: "\(name)-\(sizeName).png")
        }
      }
    }
    if shouldWrite {
      print("FM screenshots: \(output.path())")
    }
  }

  #if os(iOS)
    /// Renders menus in a real window, which can draw scroll views, at accessibility sizes.
    @Test func rendersMenusAtAccessibilitySizes() async throws {
      let pad = InputDevices(hasGamepad: true)
      let screens: [(String, AppScreen, InputDevices)] = [
        ("title", .title, pad),
        ("connect", .connectInput, InputDevices(hasKeyboard: true)),
        ("paused", .paused, pad),
        ("paused-missing", .paused, InputDevices(hasKeyboard: true)),
        ("won", .ended(won: true), pad),
        ("paused-reading", .paused, pad),
      ]
      let textSizes: [(String, DynamicTypeSize)] = [
        ("default", .large), ("ax1", .accessibility1), ("ax5", .accessibility5),
      ]
      let windows = Self.sizes.filter {
        ["iphone", "iphone-small", "ipad-narrow", "ipad-portrait"].contains($0.name)
      }
      let scene = try #require(
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
      try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
      for (name, screen, devices) in screens {
        for (textName, textSize) in textSizes {
          for (sizeName, size) in windows {
            var selection = MenuSelection()
            if name == "paused-reading" {
              // Past the three buttons, then on to the fourth control.
              for _ in 0..<6 {
                _ = selection.handle(
                  .down, on: screen, devices: devices, usesAccessibilityText: true)
              }
            }
            let view = GameOverlayView(
              screen: screen, devices: devices, hud: HUDState(), selection: .constant(selection),
              perform: { _ in }
            )
            .background(Swatch(0xE8D3A2).color)
            .environment(\.dynamicTypeSize, textSize)
            let controller = UIHostingController(rootView: view)
            controller.safeAreaRegions = []
            let window = UIWindow(windowScene: scene)
            window.frame = CGRect(origin: .zero, size: size)
            window.rootViewController = controller
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(150))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
              window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            window.isHidden = true
            if shouldWrite {
              try write(try #require(image.cgImage), to: "ios-\(name)-\(textName)-\(sizeName).png")
            }
          }
        }
      }
      if shouldWrite {
        print("FM screenshots: \(output.path())")
      }
    }
  #endif

  @Test func exportsAppIcon() throws {
    guard shouldWrite else { return }
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let phone: [(String, Swatch, Swatch, Swatch, Swatch)] = [
      ("icon-ios", Palette.electric, Palette.sunny, Palette.tomato, Palette.navy),
      ("icon-ios-dark", Palette.navy, Palette.sunny, Palette.tomato, Palette.navy),
      // Greys for the system to tint.
      ("icon-ios-tinted", Swatch(0x000000), Swatch(0xFFFFFF), Swatch(0xB0B0B0), Swatch(0x000000)),
    ]
    for (name, background, ring, dot, edge) in phone {
      let view = ZStack {
        background.color
        RingMark(ring: ring, dot: dot, edge: edge).padding(Space.x6)
      }
      .frame(width: 1024, height: 1024)
      let image = try #require(render(view, scale: 1))
      try write(opaque(image), to: "\(name).png")
    }
    // macOS icons carry their own rounded shape inside a transparent margin.
    for pixels in [16, 32, 64, 128, 256, 512, 1024] {
      let mac = ZStack {
        RoundedRectangle(cornerRadius: 185, style: .continuous).fill(Palette.electric.color)
        // A tomato dot sinks into the blue at the smallest sizes.
        RingMark(dot: pixels <= 32 ? Palette.cream : Palette.tomato, isSimplified: pixels <= 32)
      }
      .frame(width: 824, height: 824)
      .frame(width: 1024, height: 1024)
      let image = try #require(render(mac, scale: CGFloat(pixels) / 1024))
      try write(image, to: "icon-mac-\(pixels).png")
    }
  }

  private func render(_ view: some View, scale: CGFloat) -> CGImage? {
    let renderer = ImageRenderer(content: view)
    renderer.scale = scale
    return renderer.cgImage
  }

  /// The App Store rejects an iOS icon with an alpha channel.
  private func opaque(_ image: CGImage) throws -> CGImage {
    let context = try #require(
      CGContext(
        data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    return try #require(context.makeImage())
  }

  private func write(_ image: CGImage, to name: String) throws {
    let url = output.appending(path: name)
    let destination = try #require(
      CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, nil)
    #expect(CGImageDestinationFinalize(destination))
  }
}
