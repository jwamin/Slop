import FMCore
import Observation
import SwiftUI
import Testing

@testable import FullMetal

/// The selection must not carry over between visits. These drive a hosted overlay, so they
/// also check that the view does the resetting itself.
@MainActor
struct SelectionResetTests {
  private let pad = InputDevices(hasGamepad: true)

  @Test func secondPauseStartsAtResume() async throws {
    let host = try await OverlayHost(screen: .paused, devices: pad)
    host.press(.down)
    #expect(host.press(.select) == .restart)
    try await host.show(.playing)
    try await host.show(.paused)
    #expect(host.selected == .resume)
  }

  @Test func reconnectWithoutAPressReturnsToTheFirstButton() async throws {
    let host = try await OverlayHost(screen: .paused, devices: pad)
    host.press(.down)
    host.press(.down)
    try await host.connect(InputDevices())
    #expect(host.selected == nil)
    try await host.connect(pad)
    #expect(host.selected == .resume)
  }

  @Test func aSecondLossHighlightsNothing() async throws {
    let host = try await OverlayHost(screen: .paused, devices: InputDevices())
    host.press(.down)
    #expect(host.selected == .quitToTitle)
    try await host.connect(pad)
    try await host.connect(InputDevices())
    #expect(host.selected == nil)
  }

  @Test func readingTheControlsDoesNotSurviveResume() async throws {
    let host = try await OverlayHost(screen: .paused, devices: pad)
    for _ in 0..<3 {
      host.press(.down, usesAccessibilityText: true)
    }
    #expect(host.press(.back) == .resume)
    try await host.show(.playing)
    try await host.show(.paused)
    #expect(host.selected == .resume)
  }
}

@MainActor
@Observable
private final class OverlayModel {
  var screen: AppScreen
  var devices: InputDevices
  var selection = MenuSelection()

  init(screen: AppScreen, devices: InputDevices) {
    self.screen = screen
    self.devices = devices
  }
}

private struct OverlayHarness: View {
  @Bindable var model: OverlayModel

  var body: some View {
    GameOverlayView(
      screen: model.screen, devices: model.devices, hud: HUDState(),
      selection: $model.selection, perform: { _ in })
  }
}

/// An overlay in a real window, so SwiftUI delivers its change callbacks.
@MainActor
private final class OverlayHost {
  private let model: OverlayModel
  #if os(macOS)
    private let window: NSWindow
  #else
    private let window: UIWindow
  #endif

  init(screen: AppScreen, devices: InputDevices) async throws {
    model = OverlayModel(screen: screen, devices: devices)
    let size = CGRect(x: 0, y: 0, width: 800, height: 600)
    #if os(macOS)
      window = NSWindow(
        contentRect: size, styleMask: [.borderless], backing: .buffered, defer: false)
      window.isReleasedWhenClosed = false
      window.contentView = NSHostingView(rootView: OverlayHarness(model: model))
      window.orderFrontRegardless()
    #else
      let scene = try #require(
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
      window = UIWindow(windowScene: scene)
      window.frame = size
      window.rootViewController = UIHostingController(rootView: OverlayHarness(model: model))
      window.isHidden = false
    #endif
    try await settle()
  }

  var selected: MenuAction? {
    model.selection.selected(on: model.screen, devices: model.devices)
  }

  @discardableResult
  func press(_ command: MenuCommand, usesAccessibilityText: Bool = false) -> MenuAction? {
    model.selection.handle(
      command, on: model.screen, devices: model.devices,
      usesAccessibilityText: usesAccessibilityText)
  }

  func show(_ screen: AppScreen) async throws {
    model.screen = screen
    try await settle()
  }

  func connect(_ devices: InputDevices) async throws {
    model.devices = devices
    try await settle()
  }

  private func settle() async throws {
    try await Task.sleep(for: .milliseconds(200))
  }
}
