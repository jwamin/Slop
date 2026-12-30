import FMCore
import Testing
import simd

@testable import FMSim

/// Aims at the nearest living enemy and holds the trigger until the match ends.
private func fight(_ simulation: inout Simulation, limit: Int = 60 * 180) -> [GameEvent] {
  var events: [GameEvent] = []
  for _ in 0..<limit where simulation.snapshot.match.phase == .playing {
    let player = simulation.snapshot.player
    let target = simulation.snapshot.enemies
      .filter { $0.activity != .dying }
      .min {
        simd_distance($0.position, player.position) < simd_distance($1.position, player.position)
      }
    var input = InputFrame()
    if let target {
      let offset = target.position + SIMD3(0, 1, 0) - player.eyePosition
      let pitch = atan2(offset.y, simd_length(SIMD2(offset.x, offset.z)))
      input.look = SIMD2(
        wrapAngle(Look.yaw(facing: offset) - player.yaw), pitch - player.pitch)
      input.fireHeld = true
    }
    events += simulation.step(input)
  }
  return events
}

private let arena = TestLevel.make(
  enemies: [SIMD3(0, 0, -16), SIMD3(14, 0, 10), SIMD3(-14, 0, 10)])

@Test func progressesThroughThreeWavesToAWin() {
  var simulation = Simulation(level: arena, seed: 3)
  let events = fight(&simulation)
  #expect(simulation.snapshot.match.phase == .won)
  #expect(simulation.snapshot.match.wave == 3)
  #expect(simulation.snapshot.match.enemiesRemaining == 0)
  let waves = events.compactMap { event -> String? in
    switch event {
    case .waveStarted(let number): "start \(number)"
    case .waveCleared(let number): "clear \(number)"
    case .matchWon: "won"
    default: nil
    }
  }
  #expect(waves == ["start 1", "clear 1", "start 2", "clear 2", "start 3", "clear 3", "won"])
  #expect(events.count { if case .enemyDestroyed = $0 { true } else { false } } == 19)
}

@Test func anIdlePlayerDies() {
  var simulation = Simulation(level: arena, seed: 3)
  let events = simulation.run(60 * 60)
  #expect(simulation.snapshot.match.phase == .lost)
  #expect(simulation.snapshot.player.health == 0)
  #expect(events.count { $0 == .matchLost } == 1)
  let position = simulation.snapshot.player.position
  simulation.run(30, InputFrame(move: SIMD2(1, 0), fireHeld: true))
  #expect(simulation.snapshot.player.position == position)
  #expect(simulation.snapshot.weapon.ammo == 24)
}

@Test func enemiesFindTheirWayThroughADoorway() {
  // A wall across the whole level with one 1.2 m doorway far to the side.
  let level = TestLevel.make(
    colliders: [
      TestLevel.wall(x: -6.3, z: -6, halfWidth: 13.7, halfDepth: 0.2),
      TestLevel.wall(x: 14.3, z: -6, halfWidth: 5.7, halfDepth: 0.2),
    ], enemies: [SIMD3(-10, 0, -15)])
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.waves = [.init(enemyCount: 1, enemySpeed: 3.5, spawnInterval: 0)]
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  let events = simulation.run(60 * 30)
  #expect(events.contains { if case .playerDamaged = $0 { true } else { false } })
}

@Test func enemiesDoNotAttackThroughWalls() {
  var tunables = TestLevel.targetPractice
  tunables.attackDamage = 10
  let level = TestLevel.make(
    colliders: [TestLevel.wall(x: 0, z: -0.5, halfWidth: 20)],
    enemies: [SIMD3(0, 0, -1.1)])
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  simulation.run(300)
  #expect(simulation.snapshot.player.health == 100)
}

@Test func theSameSeedAndInputGiveTheSameGame() {
  var first = Simulation(level: arena, seed: 42)
  var second = Simulation(level: arena, seed: 42)
  var script = SeededGenerator(seed: 9)
  for tick in 0..<1_500 {
    let input = InputFrame(
      move: SIMD2(script.float(in: -1...1), script.float(in: -1...1)),
      look: SIMD2(script.float(in: -0.1...0.1), script.float(in: -0.02...0.02)),
      fireHeld: tick % 90 < 45)
    #expect(first.step(input) == second.step(input))
    #expect(first.snapshot == second.snapshot)
  }
}

@Test func resetRestoresTheOpeningStateInANewEpoch() {
  var simulation = Simulation(level: arena, seed: 5)
  let opening = simulation.snapshot
  let firstRun = simulation.run(600, InputFrame(move: SIMD2(0.3, 1), fireHeld: true))
  simulation.reset(seed: 5)
  var expected = opening
  expected.epoch = opening.epoch + 1
  #expect(simulation.snapshot == expected)
  #expect(simulation.run(600, InputFrame(move: SIMD2(0.3, 1), fireHeld: true)) == firstRun)
}

@Test func aDestroyedEnemyExplodesAsItLeavesTheSnapshot() {
  var simulation = Simulation(
    level: TestLevel.make(enemies: [SIMD3(0, 0, -5)]), seed: 1,
    tunables: TestLevel.targetPractice)
  simulation.run(1)
  simulation.aim(at: SIMD3(0, 1, -5))
  var destroyed: Int?
  var exploded: [Int] = []
  for tick in 0..<240 {
    let events = simulation.step(InputFrame(fireHeld: destroyed == nil))
    for event in events {
      if case .enemyDestroyed = event { destroyed = tick }
      if case .enemyExploded(let id, let position) = event {
        exploded.append(tick)
        #expect(id == 1 && position.z == -5)
        #expect(simulation.snapshot.enemies.isEmpty)
      }
    }
    // The match ends with the last enemy still to blow up.
    if destroyed != nil, exploded.isEmpty {
      #expect(simulation.snapshot.enemies.map(\.activity) == [.dying])
    }
  }
  let ticks = Int((Double(Conventions.enemyDyingDuration) / Conventions.tickDuration).rounded())
  // The tick of the killing shot counts as the first.
  #expect(exploded == [destroyed.map { $0 + ticks - 1 }])
}
