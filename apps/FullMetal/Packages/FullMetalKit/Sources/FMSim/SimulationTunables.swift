import FMCore

/// The numbers that shape how the game plays.
///
/// Distances are metres, times seconds, speeds metres per second, angles radians. Timers are
/// rounded to whole simulation ticks.
public struct SimulationTunables: Sendable, Equatable {
  /// One wave of enemies.
  public struct Wave: Sendable, Equatable {
    /// Enemies in the wave.
    public var enemyCount: Int
    public var enemySpeed: Float
    /// Time between two spawns.
    public var spawnInterval: Float

    /// Creates a wave.
    public init(enemyCount: Int, enemySpeed: Float, spawnInterval: Float) {
      self.enemyCount = enemyCount
      self.enemySpeed = enemySpeed
      self.spawnInterval = spawnInterval
    }
  }

  // MARK: Player

  public var walkSpeed: Float = 4.5
  /// Applies only while moving mostly forwards.
  public var sprintSpeed: Float = 7
  public var acceleration: Float = 45
  public var deceleration: Float = 55
  /// Speed factor at the deepest wading depth; 1 on dry land.
  public var wadingSpeedFactor: Float = 0.65
  public var playerHealth: Float = 100
  /// Health restored when a wave is cleared.
  public var waveClearHeal: Float = 35

  // MARK: Weapon

  public var magazineSize = 24
  public var fireInterval: Float = 0.12
  public var reloadDuration: Float = 1.4
  /// How long a press made during the cooldown is remembered.
  public var firePressBuffer: Float = 0.1
  public var weaponDamage: Float = 34
  /// Damage factor for hits above `headHeight`.
  public var headDamageFactor: Float = 2
  /// Height above an enemy's feet where its head starts.
  public var headHeight: Float = 1.4
  public var weaponRange: Float = 100
  /// Spread added by each shot. The first shot after a pause is exact.
  public var spreadPerShot: Float = 0.004
  public var maximumSpread: Float = 0.022
  /// Spread recovered per second.
  public var spreadRecovery: Float = 0.08
  public var impactLifetime: Float = 4
  public var maximumImpacts = 64

  // MARK: Enemies

  public var enemyHealth: Float = 100
  /// Time an enemy takes to appear; it neither moves nor attacks.
  public var spawnDuration: Float = 0.9
  /// Time a destroyed enemy stays in the snapshot.
  public var dyingDuration: Float = Conventions.enemyDyingDuration
  /// Horizontal distance at which an enemy starts an attack.
  public var attackRange: Float = 1.5
  /// Largest difference in height between an enemy's feet and the player's for an attack.
  public var attackHeight: Float = 1
  /// Extra distance a started attack still reaches.
  public var attackReachMargin: Float = 0.3
  /// Time from the start of an attack to the strike. Back away to dodge.
  public var attackWindup: Float = 0.45
  /// Whole length of an attack.
  public var attackDuration: Float = 1.2
  public var attackDamage: Float = 10
  /// Length of the slowdown after being hit.
  public var staggerDuration: Float = 0.18
  public var staggerSpeedFactor: Float = 0.25
  public var maximumLivingEnemies = 6
  /// Spawn points nearer to the player than this are avoided.
  public var minimumSpawnDistance: Float = 12
  /// Spawn points within this height of the player count as being on its floor.
  public var spawnLevelHeight: Float = 1.9
  /// Spawn points with a longer walk to the player than this are left alone while nearer
  /// ones will do, so that a wave arrives soon on a large level.
  public var maximumSpawnDistance: Float = 45

  // MARK: Waves

  /// Time before the first wave.
  public var openingDelay: Float = 2
  /// Time between clearing a wave and the next one.
  public var intermission: Float = 4
  /// Must not be empty.
  public var waves: [Wave] = [
    Wave(enemyCount: 4, enemySpeed: 2.8, spawnInterval: 1.6),
    Wave(enemyCount: 6, enemySpeed: 3.3, spawnInterval: 1.2),
    Wave(enemyCount: 9, enemySpeed: 3.8, spawnInterval: 0.9),
  ]

  /// Creates the default tuning.
  public init() {}
}
