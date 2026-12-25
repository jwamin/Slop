import FMCore
import Testing
import simd

@testable import FMSim

private let forward = InputFrame(move: SIMD2(0, 1), sprint: true)

@Test func walksAndSprintsAtTunedSpeeds() {
  var simulation = Simulation(level: TestLevel.make(enemies: []), seed: 1)
  simulation.run(30, InputFrame(move: SIMD2(0, 1)))
  #expect(abs(simd_length(simulation.snapshot.player.velocity) - 4.5) < 0.01)
  simulation.run(30, forward)
  #expect(abs(simd_length(simulation.snapshot.player.velocity) - 7) < 0.01)
  simulation.run(30)
  #expect(simulation.snapshot.player.velocity == .zero)
}

@Test(arguments: [Float(0), 0.3, -0.6, 1.2])
func doesNotTunnelThroughThinWallsAtMaximumSpeed(approach: Float) {
  var tunables = SimulationTunables()
  tunables.sprintSpeed = 80
  tunables.acceleration = 10_000
  let level = TestLevel.make(
    colliders: [TestLevel.wall(x: 0, z: -5, halfWidth: 20, halfDepth: 0.01)], yaw: approach)
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  for _ in 0..<120 {
    _ = simulation.step(forward)
    #expect(simulation.snapshot.player.position.z >= -5 + 0.01 + ActorMetrics.playerRadius - 0.01)
  }
}

@Test func slidesAlongAWall() {
  let level = TestLevel.make(colliders: [TestLevel.wall(x: 0, z: -2, halfWidth: 20)], yaw: 0.5)
  var simulation = Simulation(level: level, seed: 1)
  simulation.run(90, forward)
  let player = simulation.snapshot.player
  #expect(player.position.x < -3)
  #expect(abs(player.position.z - (-1.6)) < 0.02)
}

@Test func cannotSqueezeThroughAnInsideCorner() {
  let level = TestLevel.make(
    colliders: [
      TestLevel.wall(x: 0, z: -3, halfWidth: 4),
      TestLevel.wall(x: -3, z: 0, halfWidth: 4, yaw: .pi / 2),
    ], yaw: .pi / 4)
  var simulation = Simulation(level: level, seed: 1)
  simulation.run(180, forward)
  let position = simulation.snapshot.player.position
  #expect(position.x >= -2.61 && position.z >= -2.61)
}

@Test func walksUnderALintel() {
  let lintel = Collider(
    shape: .box(center: SIMD3(0, 3.5, -3), halfExtents: SIMD3(2, 0.3, 0.3), yaw: 0),
    surface: .stone)
  var simulation = Simulation(level: TestLevel.make(colliders: [lintel]), seed: 1)
  simulation.run(90, forward)
  #expect(simulation.snapshot.player.position.z < -6)
}

@Test(arguments: [Float(0), 0.7, -1.1])
func cannotWalkOutToSea(approach: Float) {
  // The beach falls away towards -z.
  let level = TestLevel.make(height: { _, z in max(min(1 + (z + 5) * 0.2, 1), -2) }, yaw: approach)
  var simulation = Simulation(level: level, seed: 1)
  for _ in 0..<600 {
    _ = simulation.step(forward)
    #expect(simulation.snapshot.player.position.y >= -level.maximumWadeDepth - 0.001)
  }
  #expect(simulation.snapshot.player.position.y < 0)
}

@Test func followsGentleSlopesAndStopsAtSteepOnes() {
  let gentle = TestLevel.make(height: { _, z in 1 + max(-z, 0) * 0.4 })
  var climber = Simulation(level: gentle, seed: 1)
  climber.run(60, forward)
  let position = climber.snapshot.player.position
  #expect(position.y > 2)
  #expect(position.y == gentle.terrain.height(x: position.x, z: position.z))

  let steep = TestLevel.make(height: { _, z in 1 + max(-z - 3, 0) * 2 })
  var blocked = Simulation(level: steep, seed: 1)
  blocked.run(180, forward)
  #expect(blocked.snapshot.player.position.z >= -3.001)
}

@Test func staysInsideTheHeightfield() {
  var simulation = Simulation(level: TestLevel.make(enemies: []), seed: 1)
  simulation.run(600, forward)
  #expect(simulation.snapshot.player.position.z >= -20 + ActorMetrics.playerRadius - 0.001)
}
