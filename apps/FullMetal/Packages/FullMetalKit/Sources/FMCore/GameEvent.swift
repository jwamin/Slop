/// Identifies an enemy or effect. Unique within a match; never reused.
public typealias EntityID = UInt32

/// Something that happened during a simulation tick, for audio and presentation.
///
/// Positions are world space.
public enum GameEvent: Sendable, Equatable {
  case shotFired(position: SIMD3<Float>)
  case dryFired(position: SIMD3<Float>)
  case reloadStarted(position: SIMD3<Float>)
  case reloadFinished(position: SIMD3<Float>)
  /// A shot hit the level. Never sent for enemy hits; see `enemyHit`.
  case impact(position: SIMD3<Float>, normal: SIMD3<Float>, surface: Surface)
  case enemySpawned(id: EntityID, position: SIMD3<Float>)
  case enemyHit(id: EntityID, position: SIMD3<Float>)
  case enemyAttacked(id: EntityID, position: SIMD3<Float>)
  /// An enemy's health ran out. It starts to overload, still in the snapshot as `.dying`.
  case enemyDestroyed(id: EntityID, position: SIMD3<Float>)
  /// A destroyed enemy's power cell blew up: sent on the tick it leaves the snapshot, about
  /// `Conventions.enemyDyingDuration` after its `enemyDestroyed`.
  case enemyExploded(id: EntityID, position: SIMD3<Float>)
  case playerDamaged(amount: Float, source: SIMD3<Float>)
  case playerDied(position: SIMD3<Float>)
  case waveStarted(number: Int)
  case waveCleared(number: Int)
  case matchWon
  case matchLost
}
