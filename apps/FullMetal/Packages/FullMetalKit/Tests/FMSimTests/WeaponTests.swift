import FMCore
import Testing
import simd

@testable import FMSim

private let shot = InputFrame(fireHeld: true, firePressed: true)
private let chest = SIMD3<Float>(0, 2, -10)

private func hits(_ events: [GameEvent]) -> Int {
  events.count { if case .enemyHit = $0 { true } else { false } }
}

private func impacts(_ events: [GameEvent]) -> [(position: SIMD3<Float>, surface: Surface)] {
  events.compactMap {
    if case .impact(let position, _, let surface) = $0 { (position, surface) } else { nil }
  }
}

private func range(colliders: [Collider] = []) -> Simulation {
  let level = TestLevel.make(colliders: colliders, enemies: [SIMD3(0, 0, -10)])
  var simulation = Simulation(level: level, seed: 1, tunables: TestLevel.targetPractice)
  simulation.run(1)
  return simulation
}

@Test func hitsTheEnemyBeforeAWallBehindIt() {
  var simulation = range(colliders: [TestLevel.wall(x: 0, z: -14, halfWidth: 3)])
  simulation.aim(at: chest)
  let events = simulation.run(1, shot)
  #expect(hits(events) == 1)
  #expect(impacts(events).isEmpty)
  #expect(abs(simulation.snapshot.enemies[0].health - 0.66) < 0.001)
  #expect(simulation.snapshot.weapon.secondsSinceHit == 0)
}

@Test func hitsOnlyTheNearerOfTwoEnemiesInLine() {
  var tunables = TestLevel.targetPractice
  tunables.waves = [.init(enemyCount: 2, enemySpeed: 0, spawnInterval: 0)]
  let level = TestLevel.make(enemies: [SIMD3(0, 0, -12), SIMD3(0, 0, -8)])
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  simulation.run(2)
  simulation.aim(at: SIMD3(0, 2, -8))
  let events = simulation.run(1, shot)
  #expect(hits(events) == 1)
  for enemy in simulation.snapshot.enemies {
    #expect((enemy.health < 1) == (enemy.position.z > -10))
  }
  #expect(simulation.snapshot.enemies.count == 2)
}

@Test func isBlockedByAWall() {
  var simulation = range(colliders: [TestLevel.wall(x: 0, z: -6, halfWidth: 3)])
  simulation.aim(at: chest)
  let events = simulation.run(1, shot)
  #expect(hits(events) == 0)
  #expect(impacts(events).first?.surface == .metal)
  #expect(abs((impacts(events).first?.position.z ?? 0) - (-5.95)) < 0.001)
  #expect(simulation.snapshot.impacts.count == 1)
}

@Test func isBlockedByTerrain() {
  // A ridge between the player and the enemy.
  let level = TestLevel.make(
    height: { _, z in z == -5 ? 4 : 1 }, enemies: [SIMD3(0, 0, -10)])
  var simulation = Simulation(level: level, seed: 1, tunables: TestLevel.targetPractice)
  simulation.run(1)
  simulation.aim(at: chest)
  let events = simulation.run(1, shot)
  #expect(hits(events) == 0)
  #expect(impacts(events).first?.surface == .sand)
  let point = impacts(events).first?.position ?? .zero
  #expect(abs(point.y - level.terrain.height(x: point.x, z: point.z)) < 0.001)
}

@Test func headShotsHurtMoreAndImpactsExpire() {
  var simulation = range()
  simulation.aim(at: SIMD3(0, 2.7, -10))
  simulation.run(1, shot)
  #expect(abs(simulation.snapshot.enemies[0].health - 0.32) < 0.001)

  simulation.aim(at: SIMD3(5, 1, -5))
  simulation.run(20)
  simulation.run(1, shot)
  #expect(simulation.snapshot.impacts.count == 1)
  simulation.run(240)
  #expect(simulation.snapshot.impacts.isEmpty)
}

@Test func firesAtTheTunedRateAndReloads() {
  var simulation = Simulation(level: TestLevel.make(enemies: []), seed: 1)
  let first = simulation.run(60, InputFrame(fireHeld: true))
  #expect(first.count { if case .shotFired = $0 { true } else { false } } == 9)
  #expect(simulation.snapshot.weapon.ammo == 15)

  let rest = simulation.run(15 * 7 + 5, InputFrame(fireHeld: true))
  #expect(rest.contains { if case .dryFired = $0 { true } else { false } })
  #expect(rest.contains { if case .reloadStarted = $0 { true } else { false } })
  #expect(simulation.snapshot.weapon.ammo == 0)
  #expect(simulation.snapshot.weapon.reloadProgress != nil)

  let done = simulation.run(84)
  #expect(done.contains { if case .reloadFinished = $0 { true } else { false } })
  #expect(simulation.snapshot.weapon.ammo == 24)
  #expect(simulation.snapshot.weapon.reloadProgress == nil)
}

@Test func remembersAPressMadeJustBeforeTheCooldownEnds() {
  var simulation = Simulation(level: TestLevel.make(enemies: []), seed: 1)
  simulation.run(1, shot)
  simulation.run(3)
  simulation.run(1, InputFrame(firePressed: true))
  simulation.run(5)
  #expect(simulation.snapshot.weapon.ammo == 22)
}
