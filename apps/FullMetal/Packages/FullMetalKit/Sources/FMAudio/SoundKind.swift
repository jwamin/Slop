import FMCore

/// Every sound the game can make.
enum SoundKind: Hashable, CaseIterable {
  case shot
  case dryFire
  case reloadStart
  case reloadFinish
  case impact(Surface)
  case enemySpawn
  case enemyHit
  case enemyAttack
  case enemyDestroyed
  case enemyExploded
  case playerDamaged
  case playerDied
  case waveStarted
  case waveCleared
  case matchWon
  case matchLost
  case surf

  static var allCases: [SoundKind] {
    [
      .shot, .dryFire, .reloadStart, .reloadFinish, .enemySpawn, .enemyHit, .enemyAttack,
      .enemyDestroyed, .enemyExploded, .playerDamaged, .playerDied, .waveStarted, .waveCleared,
      .matchWon, .matchLost, .surf,
    ] + Surface.allCases.map { .impact($0) }
  }

  /// Which voice gives way when all are busy: higher wins.
  var priority: Int {
    switch self {
    case .matchWon, .matchLost, .playerDied: 4
    case .shot, .playerDamaged, .waveStarted, .waveCleared: 3
    case .enemyAttack, .enemyDestroyed, .enemyExploded, .enemySpawn: 2
    case .enemyHit, .dryFire, .reloadStart, .reloadFinish: 1
    case .impact, .surf: 0
    }
  }
}

/// A sound to play once. A `nil` position means it is not spatialised.
struct SoundCue: Equatable {
  var kind: SoundKind
  var position: SIMD3<Float>?

  /// The sound for an event. The player's own sounds and match announcements are not
  /// spatialised; `playerDamaged` comes from the direction of its source.
  init(_ event: GameEvent) {
    switch event {
    case .shotFired: self.init(kind: .shot)
    case .dryFired: self.init(kind: .dryFire)
    case .reloadStarted: self.init(kind: .reloadStart)
    case .reloadFinished: self.init(kind: .reloadFinish)
    case .impact(let position, _, let surface):
      self.init(kind: .impact(surface), position: position)
    case .enemySpawned(_, let position): self.init(kind: .enemySpawn, position: position)
    case .enemyHit(_, let position): self.init(kind: .enemyHit, position: position)
    case .enemyAttacked(_, let position): self.init(kind: .enemyAttack, position: position)
    case .enemyDestroyed(_, let position): self.init(kind: .enemyDestroyed, position: position)
    case .enemyExploded(_, let position): self.init(kind: .enemyExploded, position: position)
    case .playerDamaged(_, let source): self.init(kind: .playerDamaged, position: source)
    case .playerDied: self.init(kind: .playerDied)
    case .waveStarted: self.init(kind: .waveStarted)
    case .waveCleared: self.init(kind: .waveCleared)
    case .matchWon: self.init(kind: .matchWon)
    case .matchLost: self.init(kind: .matchLost)
    }
  }

  private init(kind: SoundKind, position: SIMD3<Float>? = nil) {
    self.kind = kind
    self.position = position
  }
}
