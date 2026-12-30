import FMCore
import Testing

@testable import FMAudio

private let events: [GameEvent] = [
  .shotFired(position: .zero), .dryFired(position: .zero), .reloadStarted(position: .zero),
  .reloadFinished(position: .zero),
  .impact(position: .zero, normal: SIMD3(0, 1, 0), surface: .metal),
  .enemySpawned(id: 1, position: .zero), .enemyHit(id: 1, position: .zero),
  .enemyAttacked(id: 1, position: .zero), .enemyDestroyed(id: 1, position: .zero),
  .enemyExploded(id: 1, position: .zero), .playerDamaged(amount: 10, source: .zero),
  .playerDied(position: .zero), .waveStarted(number: 1),
  .waveCleared(number: 1), .matchWon, .matchLost,
]

@Test(arguments: SoundKind.allCases)
func soundIsAudibleAndUnclipped(kind: SoundKind) {
  let samples = SoundSynthesizer.samples(for: kind)
  #expect(samples.allSatisfy { $0.isFinite })
  let peak = samples.reduce(0) { max($0, abs($1)) }
  #expect(peak > 0.1)
  #expect(peak <= 1)
}

@Test func synthesisIsDeterministic() {
  #expect(SoundSynthesizer.samples(for: .shot) == SoundSynthesizer.samples(for: .shot))
}

@Test func theBlastOutlastsAndOutweighsTheOverload() {
  let overload = SoundSynthesizer.samples(for: .enemyDestroyed)
  let blast = SoundSynthesizer.samples(for: .enemyExploded)
  #expect(overload.count < blast.count)
  #expect(overload.map(abs).max()! < blast.map(abs).max()!)
  // The overload is over before the blast is due.
  let due = Double(Conventions.enemyDyingDuration) * SoundSynthesizer.sampleRate
  #expect(Double(overload.count) < due)
}

@Test func surfLoopsWithoutAJump() throws {
  let samples = SoundSynthesizer.samples(for: .surf)
  let first = try #require(samples.first)
  let last = try #require(samples.last)
  #expect(abs(first - last) < 0.05)
}

@Test(arguments: events)
func everyEventHasASound(event: GameEvent) {
  #expect(SoundKind.allCases.contains(SoundCue(event).kind))
}

@Test func voiceLimitStealsOldestAndDropsLessImportant() {
  var pool = VoicePool(count: 2)
  #expect(pool.claim(priority: 1, duration: 10, at: 0) == 0)
  #expect(pool.claim(priority: 1, duration: 10, at: 1) == 1)
  #expect(pool.claim(priority: 0, duration: 10, at: 2) == nil)
  #expect(pool.claim(priority: 2, duration: 10, at: 3) == 0)
  #expect(pool.claim(priority: 1, duration: 10, at: 4) == 1)
  #expect(pool.busyCount(at: 4) == 2)
  #expect(pool.busyCount(at: 100) == 0)
  #expect(pool.claim(priority: 0, duration: 1, at: 100) == 0)
}
