import FMCore
import Testing
import simd

@testable import FMSim

/// The player at `(0.25, 0)`, one enemy at `(0.25, -12)` and a wall at `z = -6` between
/// them with a gap centred on `gapX`. The wall stops at `x = end`.
private func reaches(
  gapX: Float, width: Float, halfDepth: Float, end: Float = 20
) -> Bool {
  let left = gapX - width / 2
  let right = gapX + width / 2
  let level = TestLevel.make(
    colliders: [
      TestLevel.wall(x: (left - 20) / 2, z: -6, halfWidth: (left + 20) / 2, halfDepth: halfDepth),
      TestLevel.wall(
        x: (right + end) / 2, z: -6, halfWidth: (end - right) / 2, halfDepth: halfDepth),
    ],
    player: SIMD3(0.25, 0, 0), enemies: [SIMD3(0.25, 0, -12)])
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.waves = [.init(enemyCount: 1, enemySpeed: 3.5, spawnInterval: 0)]
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  return simulation.run(60 * 25).contains {
    if case .playerDamaged = $0 { true } else { false }
  }
}

/// Offsets from a navigation cell centre.
private let offsets: [Float] = [0, 0.1, 0.21, 0.25, 0.4]

@Test(arguments: [Float(0.7), 0.8, 0.9, 0.99], offsets)
func goesRoundGapsTooNarrowForAnEnemy(width: Float, offset: Float) {
  // The open end of the wall is further along, at x = 8.
  #expect(reaches(gapX: 0.25 + offset, width: width, halfDepth: 0.05, end: 8))
}

@Test(arguments: [Float(0.02), 0.2, 0.6], offsets)
func usesEveryLegalDoorway(halfDepth: Float, offset: Float) {
  #expect(reaches(gapX: 3.25 + offset, width: 1.2, halfDepth: halfDepth))
}

@Test func enemiesDoNotTunnelThroughThinWalls() {
  var tunables = TestLevel.targetPractice
  tunables.waves = [.init(enemyCount: 1, enemySpeed: 80, spawnInterval: 0)]
  let level = TestLevel.make(
    colliders: [TestLevel.wall(x: 0, z: -5, halfWidth: 20, halfDepth: 0.01)],
    enemies: [SIMD3(0.3, 0, -15)])
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  for _ in 0..<120 {
    _ = simulation.step(InputFrame())
    let z = simulation.snapshot.enemies[0].position.z
    #expect(z <= -5 - 0.01 - ActorMetrics.enemyRadius + 0.01)
  }
  #expect(simulation.snapshot.enemies[0].position.z > -6)
}

@Test(arguments: [Float(0.15), 0.4, -0.6], offsets)
func usesLegalDoorwaysInAngledWalls(yaw: Float, offset: Float) {
  let along = SIMD2(cos(yaw), -sin(yaw))
  let middle = SIMD2(offset, -6)
  // Two long wall pieces leave a 1.2 m doorway and run past both edges of the level.
  let colliders = [Float(-1), 1].map { side in
    let center = middle + along * side * (0.6 + 15)
    return TestLevel.wall(x: center.x, z: center.y, halfWidth: 15, halfDepth: 0.2, yaw: yaw)
  }
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.waves = [.init(enemyCount: 1, enemySpeed: 3.5, spawnInterval: 0)]
  let level = TestLevel.make(colliders: colliders, enemies: [SIMD3(0, 0, -15)])
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  let events = simulation.run(60 * 25)
  #expect(events.contains { if case .playerDamaged = $0 { true } else { false } })
}
