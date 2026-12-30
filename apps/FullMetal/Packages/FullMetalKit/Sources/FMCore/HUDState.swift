/// What the heads-up display shows.
public struct HUDState: Sendable, Equatable {
  public var health: Float
  public var maximumHealth: Float
  public var ammo: Int
  public var magazineSize: Int
  /// 0...1 while reloading, otherwise `nil`.
  public var reloadProgress: Float?
  public var wave: Int
  public var waveCount: Int
  public var enemiesRemaining: Int
  public var secondsSinceHit: Float
  public var secondsSinceDamaged: Float
  /// Direction of the latest damage relative to the view: 0 ahead, positive to the left.
  public var damageAngle: Float

  /// Creates a HUD state directly, for previews and tests.
  public init(
    health: Float = 100, maximumHealth: Float = 100, ammo: Int = 0, magazineSize: Int = 0,
    reloadProgress: Float? = nil, wave: Int = 1, waveCount: Int = 3, enemiesRemaining: Int = 0,
    secondsSinceHit: Float = Conventions.neverAge,
    secondsSinceDamaged: Float = Conventions.neverAge, damageAngle: Float = 0
  ) {
    self.health = health
    self.maximumHealth = maximumHealth
    self.ammo = ammo
    self.magazineSize = magazineSize
    self.reloadProgress = reloadProgress
    self.wave = wave
    self.waveCount = waveCount
    self.enemiesRemaining = enemiesRemaining
    self.secondsSinceHit = secondsSinceHit
    self.secondsSinceDamaged = secondsSinceDamaged
    self.damageAngle = damageAngle
  }

  /// Derives the HUD from a snapshot.
  public init(snapshot: WorldSnapshot) {
    let player = snapshot.player
    let towardsSource = player.damageSource - player.position
    self.init(
      health: player.health,
      maximumHealth: player.maximumHealth,
      ammo: snapshot.weapon.ammo,
      magazineSize: snapshot.weapon.magazineSize,
      reloadProgress: snapshot.weapon.reloadProgress,
      wave: snapshot.match.wave,
      waveCount: snapshot.match.waveCount,
      enemiesRemaining: snapshot.match.enemiesRemaining,
      secondsSinceHit: snapshot.weapon.secondsSinceHit,
      secondsSinceDamaged: player.secondsSinceDamaged,
      damageAngle: wrapAngle(Look.yaw(facing: towardsSource) - player.yaw)
    )
  }
}
