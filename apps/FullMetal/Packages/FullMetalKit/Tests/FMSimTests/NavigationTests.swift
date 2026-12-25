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

/// Whether a single enemy at `enemy` gets to hurt a motionless player.
private func attacks(_ level: LevelData, within seconds: Int = 30) -> Bool {
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.minimumSpawnDistance = 0
  tunables.waves = [.init(enemyCount: 1, enemySpeed: 3.5, spawnInterval: 0)]
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  return simulation.run(60 * seconds).contains {
    if case .playerDamaged = $0 { true } else { false }
  }
}

@Test(arguments: [Float(0), 0.3, 0.75], [Float(0.4), 0.6, 0.8, 1])
func reachesAPlayerStandingBesideALowObstacle(yaw: Float, gap: Float) {
  // A bench on sloping ground with the player close beside it, at many angles.
  let bench = Collider(
    shape: .box(center: SIMD3(0, 1.35, 0), halfExtents: SIMD3(3, 0.6, 0.65), yaw: yaw),
    surface: .stone)
  for step in 0..<16 {
    let angle = Float(step) / 16 * 2 * .pi
    let local = SIMD2(cos(angle) * (3 + gap), sin(angle) * (0.65 + gap))
    let player = SIMD3(
      cos(yaw) * local.x + sin(yaw) * local.y, 0, -sin(yaw) * local.x + cos(yaw) * local.y)
    let level = TestLevel.make(
      height: { x, _ in 1 + x * 0.02 }, colliders: [bench], player: player,
      enemies: [SIMD3(1, 0, -12)])
    #expect(attacks(level), "angle \(angle)")
  }
}

@Test(arguments: 0..<9)
func goesRoundALowWallBeyondAHump(step: Int) {
  // The middle of the straight line is on a hump higher than the top of the wall.
  let wall = Collider(
    shape: .box(center: SIMD3(0, 1.5, -9), halfExtents: SIMD3(4, 0.5, 0.2), yaw: 0),
    surface: .stone)
  let level = TestLevel.make(
    height: { _, z in 1 + 2 * max(0, 1 - abs(z) / 6) }, colliders: [wall],
    player: SIMD3(Float(step) * 0.4 - 1.6, 0, 12), enemies: [SIMD3(0, 0, -13)])
  #expect(attacks(level, within: 60))
}
