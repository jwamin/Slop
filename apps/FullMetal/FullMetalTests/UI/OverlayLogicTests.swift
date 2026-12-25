import FMCore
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

  @Test func missingDevicesLeaveOnlyQuit() {
    let none = InputDevices(hasKeyboard: true)
    var selection = MenuSelection()
    #expect(selection.handle(.select, on: .paused, devices: none) == .quitToTitle)
    #expect(MenuItem.items(for: .paused, devices: none).map(\.isEnabled) == [false, false, true])
    #expect(
      MenuItem.items(for: .ended(won: true), devices: none).map(\.isEnabled) == [false, true])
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

  @Test func textPairsMeetContrast() {
    let fills = [Palette.cream, Palette.sunny, Palette.tomato, Palette.mint, Palette.tangerine]
    for fill in fills {
      #expect(Palette.navy.contrast(with: fill) >= 4.5)
    }
  }
}
