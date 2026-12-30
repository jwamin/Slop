/// Whether a match is still running.
public enum GamePhase: Sendable, Equatable {
  case playing
  case won
  case lost
}

/// The player at one tick.
public struct PlayerState: Sendable, Equatable {
  /// At the feet.
  public var position: SIMD3<Float>
  /// `y` is the vertical speed while falling, otherwise 0.
  public var velocity: SIMD3<Float>
  public var yaw: Float
  public var pitch: Float
  public var health: Float
  public var maximumHealth: Float
  public var secondsSinceDamaged: Float
  /// Where the latest damage came from.
  public var damageSource: SIMD3<Float>
  /// Falling, with no ground under the feet.
  public var isAirborne: Bool

  /// Creates a player state.
  public init(
    position: SIMD3<Float> = .zero, velocity: SIMD3<Float> = .zero, yaw: Float = 0,
    pitch: Float = 0, health: Float = 100, maximumHealth: Float = 100,
    secondsSinceDamaged: Float = Conventions.neverAge, damageSource: SIMD3<Float> = .zero,
    isAirborne: Bool = false
  ) {
    self.position = position
    self.velocity = velocity
    self.yaw = yaw
    self.pitch = pitch
    self.health = health
    self.maximumHealth = maximumHealth
    self.secondsSinceDamaged = secondsSinceDamaged
    self.damageSource = damageSource
    self.isAirborne = isAirborne
  }

  /// The camera position.
  public var eyePosition: SIMD3<Float> {
    position + SIMD3(0, ActorMetrics.playerEyeHeight, 0)
  }
}

/// The player's weapon at one tick.
public struct WeaponState: Sendable, Equatable {
  /// Rounds in the magazine. Reserve ammunition is unlimited.
  public var ammo: Int
  public var magazineSize: Int
  /// 0...1 while reloading, otherwise `nil`.
  public var reloadProgress: Float?
  /// Drives recoil and muzzle flash.
  public var secondsSinceShot: Float
  /// Drives the hit marker.
  public var secondsSinceHit: Float

  /// Creates a weapon state.
  public init(
    ammo: Int = 0, magazineSize: Int = 0, reloadProgress: Float? = nil,
    secondsSinceShot: Float = Conventions.neverAge,
    secondsSinceHit: Float = Conventions.neverAge
  ) {
    self.ammo = ammo
    self.magazineSize = magazineSize
    self.reloadProgress = reloadProgress
    self.secondsSinceShot = secondsSinceShot
    self.secondsSinceHit = secondsSinceHit
  }
}

/// What an enemy is doing.
public enum EnemyActivity: Sendable, Equatable {
  case spawning
  case chasing
  case attacking
  case dying
}

/// An enemy at one tick.
public struct EnemyState: Sendable, Equatable, Identifiable {
  public var id: EntityID
  /// At the feet.
  public var position: SIMD3<Float>
  public var yaw: Float
  /// Remaining health, 0...1.
  public var health: Float
  public var activity: EnemyActivity
  /// Seconds spent in `activity`.
  public var activityTime: Float
  public var secondsSinceHit: Float

  /// Creates an enemy state.
  public init(
    id: EntityID, position: SIMD3<Float>, yaw: Float = 0, health: Float = 1,
    activity: EnemyActivity = .chasing, activityTime: Float = 0,
    secondsSinceHit: Float = Conventions.neverAge
  ) {
    self.id = id
    self.position = position
    self.yaw = yaw
    self.health = health
    self.activity = activity
    self.activityTime = activityTime
    self.secondsSinceHit = secondsSinceHit
  }
}

/// A short-lived mark where a shot hit the level (terrain or a collider).
///
/// Shots that hit an enemy create none: they show through `EnemyState.secondsSinceHit` and
/// `GameEvent.enemyHit`. The simulation removes impacts when they expire.
public struct ImpactState: Sendable, Equatable, Identifiable {
  public var id: EntityID
  public var position: SIMD3<Float>
  public var normal: SIMD3<Float>
  public var surface: Surface
  public var age: Float

  /// Creates an impact.
  public init(
    id: EntityID, position: SIMD3<Float>, normal: SIMD3<Float>, surface: Surface, age: Float = 0
  ) {
    self.id = id
    self.position = position
    self.normal = normal
    self.surface = surface
    self.age = age
  }
}

/// Progress through the waves.
public struct MatchState: Sendable, Equatable {
  public var phase: GamePhase
  /// Current wave, counting from 1.
  public var wave: Int
  public var waveCount: Int
  /// Enemies of this wave still to destroy, including those not yet spawned.
  public var enemiesRemaining: Int

  /// Creates a match state.
  public init(
    phase: GamePhase = .playing, wave: Int = 1, waveCount: Int = 3, enemiesRemaining: Int = 0
  ) {
    self.phase = phase
    self.wave = wave
    self.waveCount = waveCount
    self.enemiesRemaining = enemiesRemaining
  }
}

/// An immutable picture of the world after a simulation tick.
public struct WorldSnapshot: Sendable, Equatable {
  /// Changes on every reset. Consumers drop history when it changes.
  public var epoch: UInt32
  /// Ticks since the reset.
  public var tick: UInt64
  public var player: PlayerState
  public var weapon: WeaponState
  public var enemies: [EnemyState]
  public var impacts: [ImpactState]
  public var match: MatchState

  /// Creates a snapshot.
  public init(
    epoch: UInt32 = 0, tick: UInt64 = 0, player: PlayerState = PlayerState(),
    weapon: WeaponState = WeaponState(), enemies: [EnemyState] = [],
    impacts: [ImpactState] = [], match: MatchState = MatchState()
  ) {
    self.epoch = epoch
    self.tick = tick
    self.player = player
    self.weapon = weapon
    self.enemies = enemies
    self.impacts = impacts
    self.match = match
  }

  /// Seconds of simulated time since the reset.
  public var time: Double {
    Double(tick) * Conventions.tickDuration
  }

  /// Returns the state between `previous` and this snapshot, for display.
  ///
  /// Positions, angles and velocities are interpolated, as is an enemy's `activityTime` while
  /// its activity is unchanged; everything else is taken from this snapshot. Entities are matched by `id`; new ones are not interpolated. Across a reset
  /// (different `epoch`) this snapshot is returned unchanged.
  ///
  /// - Parameters:
  ///   - previous: The snapshot of the tick before.
  ///   - alpha: 0 gives the previous positions, 1 the current ones.
  public func interpolated(from previous: WorldSnapshot, alpha: Float) -> WorldSnapshot {
    guard previous.epoch == epoch else { return self }
    var result = self
    result.player.position = lerp(previous.player.position, player.position, alpha)
    result.player.velocity = lerp(previous.player.velocity, player.velocity, alpha)
    result.player.yaw = lerpAngle(previous.player.yaw, player.yaw, alpha)
    result.player.pitch = lerp(previous.player.pitch, player.pitch, alpha)
    let earlier = Dictionary(
      previous.enemies.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    for index in result.enemies.indices {
      let current = result.enemies[index]
      guard let old = earlier[current.id] else { continue }
      result.enemies[index].position = lerp(old.position, current.position, alpha)
      result.enemies[index].yaw = lerpAngle(old.yaw, current.yaw, alpha)
      if old.activity == current.activity, old.activityTime <= current.activityTime {
        result.enemies[index].activityTime = lerp(old.activityTime, current.activityTime, alpha)
      }
    }
    return result
  }
}

/// The deterministic game, implemented by FMSim.
///
/// The same level, seed and input sequence must give the same snapshots and events.
public protocol Simulating {
  /// The state after the latest tick.
  var snapshot: WorldSnapshot { get }

  /// Advances exactly `Conventions.tickDuration` and returns what happened.
  mutating func step(_ input: InputFrame) -> [GameEvent]

  /// Starts a new match and increases `snapshot.epoch`.
  mutating func reset(seed: UInt64)
}
