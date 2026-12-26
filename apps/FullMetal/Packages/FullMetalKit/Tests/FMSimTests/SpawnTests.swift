import FMCore
import Testing
import simd

@testable import FMSim

/// Where the first enemy of a match appears, for spawn points straight ahead of the player.
private func firstSpawn(distances: [Float], seed: UInt64) -> Float? {
  let level = TestLevel.make(
    player: SIMD3(0, 0, 18), enemies: distances.map { SIMD3(0, 0, 18 - $0) })
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.maximumSpawnDistance = 20
  var simulation = Simulation(level: level, seed: seed, tunables: tunables)
  _ = simulation.step(InputFrame())
  return simulation.snapshot.enemies.first.map { 18 - $0.position.z }
}

@Test(arguments: 0..<20 as Range<UInt64>)
func enemiesAppearNearThePlayerWhenTheyCan(seed: UInt64) throws {
  let distance = try #require(firstSpawn(distances: [5, 14, 18, 30, 36], seed: seed))
  #expect([14, 18].contains(distance.rounded()))
}

@Test(arguments: 0..<20 as Range<UInt64>)
func enemiesComeFromTheNearestPointsWhenNoneIsClose(seed: UInt64) throws {
  let distance = try #require(firstSpawn(distances: [36, 22, 33, 26, 30], seed: seed))
  #expect([22, 26, 30].contains(distance.rounded()))
}
