import FMCore
import Testing
import simd

@testable import FMSim

private let height = ActorMetrics.playerHeight
private let radius = ActorMetrics.playerRadius

private func climber(
  from spawn: SIMD3<Float> = SIMD3(0, 1, 0), yaw: Float = 0,
  slabs: [Slab] = TestLevel.building
) -> Simulation {
  Simulation(
    level: TestLevel.make(player: spawn, yaw: yaw, enemies: [], slabs: slabs), seed: 1,
    tunables: quiet)
}

/// No enemies to speak of: the first wave comes after the test is over.
private var quiet: SimulationTunables {
  var tunables = SimulationTunables()
  tunables.openingDelay = 1_000
  return tunables
}

/// One quick enemy, on the floor, at once.
private var hunter: SimulationTunables {
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.minimumSpawnDistance = 0
  tunables.waves = [.init(enemyCount: 1, enemySpeed: 3.5, spawnInterval: 0)]
  return tunables
}

/// Runs until the enemy hurts the player, and says where it stood.
private func firstStrike(_ simulation: inout Simulation, seconds: Int = 40) -> SIMD3<Float>? {
  for _ in 0..<60 * seconds {
    for event in simulation.step(InputFrame()) {
      if case .playerDamaged(_, let source) = event { return source }
    }
  }
  return nil
}

@Test func climbsTwoFloorsAndComesDownAgain() {
  var simulation = climber()
  var states = simulation.walk(to: 0, -9)
  #expect(abs(simulation.snapshot.player.position.y - 4.8) < 0.001)
  states += simulation.walk(to: 4.6, -8.5)
  states += simulation.walk(to: 4.6, -17)
  #expect(abs(simulation.snapshot.player.position.y - 8.6) < 0.001)
  states += simulation.walk(to: 4.6, -8.5)
  #expect(abs(simulation.snapshot.player.position.y - 4.8) < 0.001)
  states += simulation.walk(to: 0, -9)
  states += simulation.walk(to: 0, 0)
  #expect(simulation.snapshot.player.position.y == 1)
  #expect(states.allSatisfy { !$0.isAirborne && $0.velocity.y == 0 })
  // Smoothly: no tick climbs or drops more than a sprinting tick on the slope could.
  #expect(zip(states, states.dropFirst()).allSatisfy { abs($1.position.y - $0.position.y) < 0.08 })
}

@Test func cannotEnterAStairFromTheSide() {
  var simulation = climber(from: SIMD3(3, 1, -4))
  simulation.walk(to: -3, -4, limit: 120)
  let position = simulation.snapshot.player.position
  #expect(abs(position.x - (0.6 + radius)) < 0.01 && position.y == 1)
}

@Test(arguments: [Float(0), 0.25, -0.4])
func cannotEnterAStairFromBelow(x: Float) {
  var simulation = climber(from: SIMD3(x, 1, -10))
  // Towards the foot of the flight, under which there is less and less room.
  let states = simulation.walk(to: x, 2, limit: 240)
  let top = states.map { 1 + (-1.4 - $0.position.z) * 3.8 / 6.6 }
  #expect(states.allSatisfy { $0.position.y == 1 })
  #expect(zip(states, top).allSatisfy { $1 - 0.3 >= $0.position.y + height - 0.05 })
  #expect(simulation.snapshot.player.position.z < -4.9)
}

@Test func walksUnderADeck() {
  var simulation = climber(from: SIMD3(-5, 1, 0))
  let states = simulation.walk(to: -5, -17)
  #expect(abs(simulation.snapshot.player.position.z - (-17)) < 0.2)
  #expect(states.allSatisfy { $0.position.y == 1 && !$0.isAirborne })
}

@Test func fallsOffADeckAndLands() {
  var simulation = climber(from: SIMD3(-5, 4.8, -10))
  #expect(simulation.snapshot.player.position.y == 4.8)
  let states = simulation.walk(to: -5, -4)
  let fall = states.filter(\.isAirborne)
  #expect(fall.count > 30)
  #expect(fall.allSatisfy { $0.velocity.y < 0 && $0.position.y > 1 })
  #expect(zip(fall, fall.dropFirst()).allSatisfy { $1.position.y < $0.position.y })
  #expect(states.allSatisfy { $0.position.y >= 1 })
  let end = simulation.snapshot.player
  #expect(end.position.y == 1 && !end.isAirborne && end.velocity.y == 0)
  #expect(end.health == end.maximumHealth)
}

@Test func aLongFallDoesNotPassThroughAThinFloor() {
  let slabs = [
    TestLevel.deck(x: -5...5, z: -5...0, top: 60),
    TestLevel.deck(x: -5...5, z: 0...10, top: 2, thickness: 0.02),
  ]
  var simulation = climber(from: SIMD3(0, 60, -2), yaw: .pi, slabs: slabs)
  simulation.run(60, InputFrame(move: SIMD2(0, 1), sprint: true))
  var fastest: Float = 0
  for _ in 0..<400 {
    _ = simulation.step(InputFrame())
    fastest = min(fastest, simulation.snapshot.player.velocity.y)
  }
  #expect(fastest < -30)
  #expect(simulation.snapshot.player.position.y == 2)
}

@Test func aFallBesideALedgeIsPushedClearOfIt() {
  let slabs = [
    TestLevel.deck(x: -5...5, z: -5...0, top: 8),
    // Sticks out under the edge above, less than a body's radius.
    TestLevel.deck(x: -5...5, z: -5...0.2, top: 4),
  ]
  var simulation = climber(from: SIMD3(0, 8, -1), yaw: .pi, slabs: slabs)
  let states = simulation.walk(to: 0, 0.4)
  simulation.run(120)
  let end = simulation.snapshot.player
  #expect(!states.isEmpty && !end.isAirborne)
  // Either on the ledge or clear of it.
  #expect(end.position.y == 4 || (end.position.y == 1 && end.position.z >= 0.2 + radius - 0.001))
}

@Test func enemiesNeverStepOffAnEdge() {
  // The player is below a deck that has no stairs.
  let slabs = [TestLevel.deck(x: -10...10, z: -18 ... -8, top: 4.8)]
  let level = TestLevel.make(
    player: SIMD3(0, 1, 0), enemies: [SIMD3(0, 4.8, -10)], slabs: slabs)
  var simulation = Simulation(level: level, seed: 1, tunables: hunter)
  for _ in 0..<600 {
    _ = simulation.step(InputFrame())
    #expect(simulation.snapshot.enemies.allSatisfy { $0.position.y == 4.8 })
  }
  #expect(simulation.snapshot.enemies[0].position.z < -7.9)
}

@Test(arguments: [SIMD3<Float>(-6, 8.6, -12), SIMD3(8, 8.6, -16), SIMD3(-9, 8.6, -9)])
func aRobotReachesAPlayerTwoFloorsUp(player: SIMD3<Float>) {
  let level = TestLevel.make(
    player: player, enemies: [SIMD3(0, 1, 8)], slabs: TestLevel.building)
  var simulation = Simulation(level: level, seed: 1, tunables: hunter)
  let source = firstStrike(&simulation)
  #expect(source.map { abs($0.y - 8.6) < 0.001 } == true)
}

/// Stairs turned every way, 1.2 m wide between rails, up to a landing and a deck.
@Test(arguments: [0, 0.3, 0.785, 1.1, 2.5, -2] as [Float])
func aRobotClimbsARailedStairAtAnyAngle(angle: Float) {
  let along = SIMD3(sin(angle), 0, -cos(angle))
  let side = SIMD3(-along.z, 0, along.x)
  let foot = SIMD3<Float>(0.13, 1, 0.21)
  let head = foot + along * 6.6 + SIMD3(0, 3.8, 0)
  let slabs = [
    TestLevel.flight(from: foot, to: head),
    TestLevel.flight(from: head, to: head + along * 4, width: 4),
    // Rails.
    TestLevel.flight(
      from: foot + side * 0.65 + SIMD3(0, 1, 0), to: head + side * 0.65 + SIMD3(0, 1, 0),
      width: 0.1, thickness: 1),
    TestLevel.flight(
      from: foot - side * 0.65 + SIMD3(0, 1, 0), to: head - side * 0.65 + SIMD3(0, 1, 0),
      width: 0.1, thickness: 1),
  ]
  let level = TestLevel.make(
    player: head + along * 3, enemies: [foot - along * 5], slabs: slabs)
  var simulation = Simulation(level: level, seed: 1, tunables: hunter)
  let source = firstStrike(&simulation)
  #expect(source.map { abs($0.y - 4.8) < 0.001 } == true)
}

@Test(arguments: [SIMD3<Float>(0, 4.8, -12), SIMD3(0.4, 4.8, -10)])
func aRobotDoesNotAttackThroughAFloor(player: SIMD3<Float>) {
  let slabs = [TestLevel.deck(x: -10...10, z: -18 ... -8, top: 4.8)]
  let level = TestLevel.make(
    player: player, enemies: [SIMD3(player.x, 1, player.z - 0.5)], slabs: slabs)
  var simulation = Simulation(level: level, seed: 1, tunables: hunter)
  #expect(firstStrike(&simulation, seconds: 10) == nil)
}

@Test func enemiesComeFromThePlayersFloor() {
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  let level = TestLevel.make(
    player: SIMD3(-9, 4.8, -9),
    enemies: [SIMD3(8, 1, 8), SIMD3(5, 1, 2), SIMD3(9, 4.8, -17), SIMD3(9, 8.6, -17)],
    slabs: TestLevel.building)
  for seed in 0..<10 as Range<UInt64> {
    var simulation = Simulation(level: level, seed: seed, tunables: tunables)
    _ = simulation.step(InputFrame())
    #expect(simulation.snapshot.enemies.first?.position == SIMD3(9, 4.8, -17))
  }
}

@Test func noShotOrSightLineSlipsBetweenSlabs() {
  // Two decks and a flight that share edges, at awkward angles.
  let a = SIMD2<Float>(-6.3, -7.7)
  let b = SIMD2<Float>(7.1, -9.4)
  let slabs = [
    Slab(corners: [a, b, SIMD2(8, -18), SIMD2(-8, -18)], top: 5, thickness: 0.3, surface: .stone),
    Slab(corners: [a, b, SIMD2(8, 2), SIMD2(-8, 2)], top: 5, thickness: 0.3, surface: .stone),
  ]
  let world = CollisionWorld(level: TestLevel.make(slabs: slabs))
  var random = SeededGenerator(seed: 4)
  for _ in 0..<2_000 {
    let t = random.float(in: 0.02...0.98)
    let seam = a + (b - a) * t
    let point = SIMD3(seam.x, 5 - random.float(in: 0...0.3), seam.y)
    let from = SIMD3(
      seam.x + random.float(in: -3...3), 2, seam.y + random.float(in: -3...3))
    #expect(!world.isVisible(point + (point - from), from: from))
    // Straight up through the seam.
    let up = world.raycast(origin: SIMD3(seam.x, 2, seam.y), direction: SIMD3(0, 1, 0), range: 9)
    #expect(up.map { abs($0.distance - 2.7) < 0.001 && $0.normal.y < -0.99 } == true)
  }
}

@Test func aDeckStopsShotsFromBelow() {
  let slabs = [TestLevel.deck(x: -10...10, z: -18 ... -8, top: 4.8)]
  let level = TestLevel.make(
    player: SIMD3(0, 1, 0), enemies: [SIMD3(0, 4.8, -16)], slabs: slabs)
  var simulation = Simulation(level: level, seed: 1, tunables: TestLevel.targetPractice)
  simulation.run(1)
  simulation.aim(at: SIMD3(0, 5.7, -16))
  let events = simulation.run(1, InputFrame(fireHeld: true, firePressed: true))
  #expect(!events.contains { if case .enemyHit = $0 { true } else { false } })
  #expect(events.contains { if case .impact(_, _, .stone) = $0 { true } else { false } })
}

/// A ring of wedge-shaped floor pieces is walked across without a bump.
@Test func crossesTheSeamsOfACurvedDeck() {
  func corner(_ i: Int, _ radius: Float) -> SIMD2<Float> {
    let angle = Float(i) / 32 * 2 * .pi
    return SIMD2(cos(angle), sin(angle)) * radius
  }
  let slabs = (0..<32).map { i in
    Slab(
      corners: [corner(i, 8), corner(i + 1, 8), corner(i + 1, 13), corner(i, 13)], top: 5,
      thickness: 0.3, surface: .stone)
  }
  var simulation = climber(from: SIMD3(10.5, 5, 0), slabs: slabs)
  for step in 1...24 {
    let target = corner(step, 10.5)
    let states = simulation.walk(to: target.x, target.y)
    #expect(states.allSatisfy { $0.position.y == 5 && !$0.isAirborne })
    #expect(
      simd_distance(SIMD2(simulation.snapshot.player.position.x, 0), SIMD2(target.x, 0)) < 0.2)
  }
  // And a robot follows the curve the long way.
  let level = TestLevel.make(
    player: SIMD3(10.5, 5, 0), enemies: [SIMD3(-10.5, 5, 0)], slabs: slabs)
  var chase = Simulation(level: level, seed: 1, tunables: hunter)
  #expect(firstStrike(&chase) != nil)
}

@Test func theSameSeedGivesTheSameGameOnSeveralFloors() {
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.minimumSpawnDistance = 6
  let level = TestLevel.make(
    player: SIMD3(0, 1, 0),
    enemies: [SIMD3(8, 1, 8), SIMD3(9, 4.8, -17), SIMD3(-9, 8.6, -17)],
    slabs: TestLevel.building)
  var first = Simulation(level: level, seed: 8, tunables: tunables)
  var second = Simulation(level: level, seed: 8, tunables: tunables)
  var script = SeededGenerator(seed: 3)
  for tick in 0..<1_200 {
    let input = InputFrame(
      move: SIMD2(script.float(in: -0.3...0.3), 1),
      look: SIMD2(script.float(in: -0.05...0.05), 0), fireHeld: tick % 90 < 30)
    #expect(first.step(input) == second.step(input))
    #expect(first.snapshot == second.snapshot)
  }
  first.reset(seed: 8)
  second.reset(seed: 8)
  #expect(first.snapshot == second.snapshot)
}

/// Where the first enemy appears.
private func firstSpawn(
  _ level: LevelData, within walk: Float, seed: UInt64
) -> SIMD3<Float>? {
  var tunables = SimulationTunables()
  tunables.openingDelay = 0
  tunables.minimumSpawnDistance = 0
  tunables.maximumSpawnDistance = walk
  var simulation = Simulation(level: level, seed: seed, tunables: tunables)
  _ = simulation.step(InputFrame())
  return simulation.snapshot.enemies.first?.position
}

@Test(arguments: 0..<8 as Range<UInt64>)
func spawnsAreChosenByTheWalkNotTheDistance(seed: UInt64) {
  // Just beyond a wall whose only way round is far to the side.
  let level = TestLevel.make(
    colliders: [TestLevel.wall(x: -2, z: -6, halfWidth: 19)],
    enemies: [SIMD3(0, 1, -10), SIMD3(0, 1, 16)])
  #expect(firstSpawn(level, within: 25, seed: seed)?.z == 16)
  // And with nothing within reach, the shortest walks win.
  let crowded = TestLevel.make(
    colliders: [TestLevel.wall(x: -2, z: -6, halfWidth: 19)],
    enemies: [SIMD3(0, 1, -10), SIMD3(0, 1, 16), SIMD3(4, 1, 16), SIMD3(-4, 1, 16)])
  #expect(firstSpawn(crowded, within: 1, seed: seed)?.z == 16)
}

@Test(arguments: 0..<8 as Range<UInt64>)
func aPlayerBelowDoesNotCallEnemiesFromUpstairs(seed: UInt64) {
  // The top floor is nearer as the crow flies, and far to walk.
  let level = TestLevel.make(
    player: SIMD3(-9, 1, -9), enemies: [SIMD3(-9, 8.6, -12), SIMD3(-9, 1, 12)],
    slabs: TestLevel.building)
  #expect(firstSpawn(level, within: 30, seed: seed) == SIMD3(-9, 1, 12))
}

@Test func nothingStandsOrLandsOnARail() {
  let rail = TestLevel.deck(x: -5...5, z: 0.4...0.5, top: 4)
  let slabs = [TestLevel.deck(x: -5...5, z: -5...0, top: 8), rail]
  let world = CollisionWorld(level: TestLevel.make(slabs: slabs))
  #expect(world.ground(SIMD2(0, 0.45), feet: 4) == 1)
  #expect(world.ground(SIMD2(0, 0.45), feet: 20) == 1)

  var simulation = climber(from: SIMD3(0, 8, -1), yaw: .pi, slabs: slabs)
  var states = simulation.walk(to: 0, 0.45)
  for _ in 0..<120 {
    _ = simulation.step(InputFrame())
    states.append(simulation.snapshot.player)
  }
  #expect(states.allSatisfy { $0.isAirborne || $0.position.y == 8 || $0.position.y == 1 })
  #expect(simulation.snapshot.player.position.y == 1)
  // It is still solid.
  #expect(!world.isVisible(SIMD3(0, 3.9, 2), from: SIMD3(0, 3.9, -2)))
}

/// Under a flight the way out of too little headroom can lie far to the side. Being pushed
/// there must not fling anyone.
@Test(arguments: [2, 2.6, 5] as [Float])
func sprintingUnderAFlightNeverFlingsThePlayer(width: Float) {
  let flight = TestLevel.flight(from: SIMD3(0, 1, 6), to: SIMD3(0, 4.8, -0.6), width: width)
  let sprint = SimulationTunables().sprintSpeed
  let reach = sprint * Float(Conventions.tickDuration)
  var random = SeededGenerator(seed: 5)
  var fastest: Float = 0
  var farthest: Float = 0
  for _ in 0..<150 {
    // From under the high end, or beside it, roughly towards the low end.
    let start = SIMD3(random.float(in: -4...4), 1, random.float(in: -2...2))
    var simulation = climber(from: start, yaw: .pi + random.float(in: -1.5...1.5), slabs: [flight])
    for _ in 0..<60 {
      let before = simulation.snapshot.player
      _ = simulation.step(InputFrame(move: SIMD2(0, 1), sprint: true))
      let after = simulation.snapshot.player
      // Starts inside the flight are pushed out first; that is no movement of the player's.
      guard simulation.snapshot.tick > 1, !before.isAirborne else { continue }
      fastest = max(fastest, simd_length(SIMD2(after.velocity.x, after.velocity.z)))
      farthest = max(
        farthest,
        simd_distance(
          SIMD2(before.position.x, before.position.z), SIMD2(after.position.x, after.position.z)))
    }
  }
  #expect(fastest <= sprint + 0.001)
  #expect(farthest <= reach * 1.1)
}

@Test func aMatchWonInMidAirStillLands() {
  var tunables = TestLevel.targetPractice
  tunables.weaponDamage = 1_000
  let slabs = [TestLevel.deck(x: -5...5, z: -5...0, top: 30)]
  let level = TestLevel.make(
    player: SIMD3(0, 30, -1), yaw: .pi, enemies: [SIMD3(0, 1, 15)], slabs: slabs)
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  simulation.walk(to: 0, 0.4)
  #expect(simulation.snapshot.player.isAirborne)
  simulation.aim(at: SIMD3(0, 2, 15))
  simulation.run(1, InputFrame(fireHeld: true, firePressed: true))
  #expect(simulation.snapshot.match.phase == .won)
  #expect(simulation.snapshot.player.isAirborne)

  let decided = simulation.snapshot.player
  var height = decided.position.y
  // Whatever is pressed or looked at no longer counts.
  let input = InputFrame(move: SIMD2(1, 1), look: SIMD2(0.1, 0.1), fireHeld: true)
  for _ in 0..<240 {
    _ = simulation.step(input)
    let player = simulation.snapshot.player
    #expect(player.position.y <= height && abs(player.position.x - decided.position.x) < 0.02)
    #expect(player.yaw == decided.yaw && player.pitch == decided.pitch)
    height = player.position.y
  }
  let end = simulation.snapshot.player
  #expect(end.position.y == 1 && !end.isAirborne && end.velocity == .zero)
}

@Test func aMatchLostInMidAirFallsOnAndLands() {
  var tunables = TestLevel.targetPractice
  // A robot that reaches anywhere, and kills with a blow that arrives during the fall.
  tunables.attackRange = 100
  tunables.attackHeight = 100
  tunables.attackDamage = tunables.playerHealth
  tunables.attackWindup = 1
  let slabs = [TestLevel.deck(x: -5...5, z: -5...0, top: 30)]
  let level = TestLevel.make(
    player: SIMD3(0, 30, -1), yaw: .pi, enemies: [SIMD3(0, 1, 15)], slabs: slabs)
  var simulation = Simulation(level: level, seed: 1, tunables: tunables)
  simulation.walk(to: 0, 0.4)
  #expect(simulation.snapshot.player.isAirborne)
  #expect(simulation.snapshot.match.phase == .playing)

  let fallPerTick = Conventions.gravity * Float(Conventions.tickDuration)
  var events: [GameEvent] = []
  var decidedInTheAir = false
  for _ in 0..<300 {
    let before = simulation.snapshot
    events += simulation.step(InputFrame())
    let after = simulation.snapshot
    if after.player.isAirborne {
      // No jolt on the tick that decides the match, or after it.
      #expect(abs(before.player.velocity.y - after.player.velocity.y - fallPerTick) < 0.001)
      if before.match.phase == .playing, after.match.phase == .lost { decidedInTheAir = true }
    }
  }
  #expect(decidedInTheAir)
  #expect(events.filter { $0 == .matchLost }.count == 1)
  let deaths = events.filter { if case .playerDied = $0 { true } else { false } }
  #expect(deaths.count == 1)
  let end = simulation.snapshot.player
  #expect(end.position.y == 1 && !end.isAirborne && end.velocity == .zero)
}
