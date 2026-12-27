import FMCore
import Foundation
import Testing

@testable import FullMetal

@MainActor
struct OverlayLogicTests {
  private let pad = InputDevices(hasGamepad: true)

  @Test func eachScreenHasItsMenu() {
    func actions(_ screen: AppScreen) -> [MenuAction] {
      MenuItem.items(for: screen, devices: pad).map(\.action)
    }
    #expect(actions(.unsupported) == [])
    #expect(actions(.connectInput) == [])
    #expect(actions(.playing) == [])
    #expect(actions(.title) == [.start])
    #expect(actions(.paused) == [.resume, .restart, .quitToTitle])
    #expect(actions(.ended(won: true)) == [.restart, .quitToTitle])
  }

  @Test func selectionMovesAndClampsAndResetsPerScreen() {
    var selection = MenuSelection()
    #expect(selection.handle(.up, on: .paused, devices: pad) == nil)
    #expect(selection.selected(on: .paused, devices: pad) == .resume)
    for _ in 0..<5 {
      _ = selection.handle(.down, on: .paused, devices: pad)
    }
    #expect(selection.handle(.select, on: .paused, devices: pad) == .quitToTitle)
    #expect(selection.selected(on: .ended(won: false), devices: pad) == .restart)
  }

  @Test func backResumesOnlyFromPause() {
    var selection = MenuSelection()
    #expect(selection.handle(.back, on: .paused, devices: pad) == .resume)
    #expect(selection.handle(.back, on: .ended(won: true), devices: pad) == nil)
    #expect(selection.handle(.back, on: .paused, devices: InputDevices()) == nil)
  }

  @Test func missingDevicesHighlightNothingUntilAMove() {
    let none = InputDevices(hasKeyboard: true)
    var selection = MenuSelection()
    for screen in [AppScreen.paused, .ended(won: true)] {
      #expect(selection.selected(on: screen, devices: none) == nil)
      #expect(selection.handle(.select, on: screen, devices: none) == nil)
      #expect(selection.handle(.back, on: screen, devices: none) == nil)
      #expect(selection.handle(.select, on: screen, devices: none) == nil)
      #expect(selection.handle(.down, on: screen, devices: none) == nil)
      #expect(selection.selected(on: screen, devices: none) == .quitToTitle)
      #expect(selection.handle(.select, on: screen, devices: none) == .quitToTitle)
    }
    #expect(MenuItem.items(for: .paused, devices: none).map(\.isEnabled) == [false, false, true])
    #expect(
      MenuItem.items(for: .ended(won: true), devices: none).map(\.isEnabled) == [false, true])
  }

  @Test func highlightReturnsToTheFirstButtonWhenDevicesReturn() {
    let none = InputDevices()
    var selection = MenuSelection()
    _ = selection.handle(.down, on: .paused, devices: none)
    #expect(selection.selected(on: .paused, devices: pad) == .resume)
    _ = selection.handle(.down, on: .ended(won: false), devices: none)
    #expect(selection.selected(on: .ended(won: false), devices: pad) == .restart)
  }

  @Test func connectInputListsWhatIsMissing() {
    #expect(InputDevices().missing.map(\.name) == ["Controller", "Keyboard", "Mouse or trackpad"])
    #expect(
      InputDevices(hasKeyboard: true).missing.map(\.name) == ["Controller", "Mouse or trackpad"])
    #expect(pad.missing.isEmpty)
  }

  @Test func hudFormatting() {
    let readout = HUDReadout(
      HUDState(
        health: 0.4, ammo: 7, magazineSize: 12, reloadProgress: 1.5, wave: 2, waveCount: 3,
        enemiesRemaining: 5, secondsSinceHit: 0.1, secondsSinceDamaged: 0.5))
    #expect(readout.health == "1")
    #expect(readout.isHealthLow)
    #expect(readout.ammo == "7")
    #expect(readout.magazine == "12")
    #expect(readout.reloadProgress == 1)
    #expect(readout.wave == "Wave 2 of 3")
    #expect(readout.enemies == "5 left")
    #expect(readout.showsHit)
    #expect(readout.damageStrength == 0.5)

    let fresh = HUDReadout(HUDState(health: -5))
    #expect(fresh.health == "0")
    #expect(!fresh.showsHit)
    #expect(fresh.damageStrength == 0)
  }

  @Test func emptyMagazineIsCalledOut() {
    #expect(HUDReadout(HUDState(ammo: 0, magazineSize: 12)).isEmpty)
    #expect(!HUDReadout(HUDState(ammo: 0, magazineSize: 12, reloadProgress: 0.5)).isEmpty)
    #expect(!HUDReadout(HUDState(ammo: 1, magazineSize: 12)).isEmpty)
    #expect(!HUDReadout(HUDState()).isEmpty)
  }

  @Test func interfaceScaleFollowsTheWindow() {
    func factor(_ width: CGFloat, _ height: CGFloat) -> CGFloat {
      InterfaceScale(window: CGSize(width: width, height: height)).factor
    }
    #expect(factor(852, 393) == 1)
    #expect(factor(2560, 1440) == 1.8)
    #expect(factor(5120, 2880) == 2)
    #expect(factor(375, 1024) == 1)
    #expect(InterfaceScale(window: CGSize(width: 667, height: 375)).isCompact)
  }

  @Test func damageArrowPointsTheWayOfTheDamage() {
    #expect(DamageArrow.offset(angle: 0, radius: 10).height == -10)
    #expect(DamageArrow.offset(angle: .pi / 2, radius: 10).width < -9)
  }

  @Test func controlsAndAnnouncementsFollowTheDevices() {
    #expect(ControlBinding.bindings(for: .gamepad).count == 6)
    #expect(ControlBinding.bindings(for: .keyboardMouse).last?.input == "Esc or P")
    #expect(Announcement.devices(pad) == "Controls connected")
    #expect(Announcement.devices(InputDevices(hasKeyboard: true)).contains("Controller"))
  }

  @Test func largeTextReadsTheControlsBelowTheButtons() {
    var selection = MenuSelection()
    func press(_ command: MenuCommand) -> MenuAction? {
      selection.handle(command, on: .paused, devices: pad, usesAccessibilityText: true)
    }
    for _ in 0..<3 {
      _ = press(.down)
    }
    #expect(selection.readingRow(on: .paused, devices: pad) == 0)
    #expect(selection.selected(on: .paused, devices: pad) == nil)
    for _ in 0..<10 {
      _ = press(.down)
    }
    #expect(selection.readingRow(on: .paused, devices: pad) == 5)
    #expect(press(.select) == nil)
    #expect(selection.selected(on: .paused, devices: pad) == .quitToTitle)
    _ = press(.down)
    _ = press(.up)
    #expect(selection.selected(on: .paused, devices: pad) == .quitToTitle)

    var ordinary = MenuSelection()
    _ = ordinary.handle(.down, on: .title, devices: pad, usesAccessibilityText: false)
    #expect(ordinary.selected(on: .title, devices: pad) == .start)
  }

  @Test func reconnectIsOneAnnouncement() {
    let message = Announcement.message(
      from: .init(heading: "Paused", missing: [.gamepad], selected: nil),
      to: .init(heading: "Paused", missing: [], selected: "Resume"), devices: pad)
    #expect(message == "Controls connected. Resume")
  }

  @Test func arrivingOnAScreenAnnouncesItsHeading() {
    let message = Announcement.message(
      from: .init(heading: AppScreen.playing.heading, missing: [], selected: nil),
      to: .init(heading: AppScreen.ended(won: true).heading, missing: [], selected: "Restart"),
      devices: pad)
    #expect(message == "Island saved! Restart")
  }

  @Test func textPairsMeetContrast() {
    let fills = [Palette.cream, Palette.sunny, Palette.tomato, Palette.mint, Palette.tangerine]
    for fill in fills {
      #expect(Palette.navy.contrast(with: fill) >= 4.5)
    }
  }

  @Test func metersStandOutFromTheirBlock() {
    #expect(Palette.electric.contrast(with: Palette.cream) >= 3)
  }
}
