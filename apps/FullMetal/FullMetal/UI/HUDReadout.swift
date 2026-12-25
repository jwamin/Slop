import FMCore
import Foundation

/// The HUD's words and flags, derived from `HUDState`.
struct HUDReadout: Equatable {
  let health: String
  let healthFraction: Double
  let isHealthLow: Bool
  let ammo: String
  let magazine: String
  let reloadProgress: Double?
  /// Nothing left to fire and not yet reloading.
  let isEmpty: Bool
  let wave: String
  let enemies: String
  let showsHit: Bool
  /// 1 just after damage, falling to 0.
  let damageStrength: Double

  init(_ state: HUDState) {
    let maximum = max(state.maximumHealth, 1)
    let points = min(max(state.health, 0), maximum)
    // Rounded up, so a living player never reads 0.
    health = String(Int(points.rounded(.up)))
    healthFraction = Double(points / maximum)
    isHealthLow = points / maximum <= HUDLimit.lowHealth
    ammo = String(max(state.ammo, 0))
    magazine = String(max(state.magazineSize, 0))
    reloadProgress = state.reloadProgress.map { Double(min(max($0, 0), 1)) }
    isEmpty = state.magazineSize > 0 && state.ammo <= 0 && state.reloadProgress == nil
    wave = String(localized: "Wave \(state.wave) of \(state.waveCount)")
    enemies = String(localized: "\(max(state.enemiesRemaining, 0)) left")
    showsHit = state.secondsSinceHit < Motion.hitMarker
    damageStrength = Double(max(0, 1 - state.secondsSinceDamaged / Motion.damage))
  }
}
