import FMCore
import simd

/// The deterministic game: movement, weapon, enemies and waves at 60 ticks per second.
public struct Simulation: Simulating, Sendable {
  private static let fallbackSpawns = 3
  /// Farther than this an enemy follows the path without first testing a straight line, which
  /// is long to test and seldom clear.
  private static let directChaseRange: Float = 20

  private struct Enemy: Sendable {
    var id: EntityID
    var position: SIMD3<Float>
    var yaw: Float
    var health: Float
    var speed: Float
    var activity: EnemyActivity = .spawning
    var activityTicks = 0
    var hitTick: Int?
  }

  private struct Impact: Sendable {
    var state: ImpactState
    var tick: Int
  }

  public private(set) var snapshot = WorldSnapshot()

  private let tunables: SimulationTunables
  private let world: CollisionWorld
  private var navigation: NavigationGrid
  private var random: SeededGenerator
  private var tick = 0
  private var epoch: UInt32 = 0
  private var nextID: EntityID = 0
  private var navigationTick = 0

  private var position = SIMD3<Float>.zero
  private var velocity = SIMD3<Float>.zero
  private var isAirborne = false
  private var yaw: Float = 0
  private var pitch: Float = 0
  private var health: Float = 0
  private var damagedTick: Int?
  private var damageSource = SIMD3<Float>.zero

  private var ammo = 0
  private var cooldownTicks = 0
  private var reloadTicks: Int?
  private var bufferedPressTicks = 0
  private var spread: Float = 0
  private var shotTick: Int?
  private var hitTick: Int?

  private var enemies: [Enemy] = []
  private var impacts: [Impact] = []
  private var phase = GamePhase.playing
  private var waveIndex = 0
  private var waveActive = false
  private var unspawned = 0
  private var waveDelayTicks = 0
  private var spawnDelayTicks = 0

  /// Creates a match on `level`.
  ///
  /// - Parameters:
  ///   - level: The static world. Without enemy spawn points, enemies appear 15 m ahead of
  ///     the player's spawn.
  ///   - seed: Decides spawn choices and weapon spread.
  ///   - tunables: Game feel. `waves` must not be empty.
  public init(level: LevelData, seed: UInt64, tunables: SimulationTunables = SimulationTunables()) {
    precondition(!tunables.waves.isEmpty, "a match needs at least one wave")
    self.tunables = tunables
    world = CollisionWorld(level: level)
    navigation = NavigationGrid(world: world)
    random = SeededGenerator(seed: seed)
    start()
  }

  public mutating func reset(seed: UInt64) {
    random = SeededGenerator(seed: seed)
    epoch &+= 1
    start()
  }

  private mutating func start() {
    let spawn = world.level.playerSpawn
    tick = 0
    nextID = 0
    position = feet(of: spawn)
    velocity = .zero
    isAirborne = false
    yaw = wrapAngle(spawn.yaw)
    pitch = 0
    health = tunables.playerHealth
    damagedTick = nil
    damageSource = .zero
    ammo = tunables.magazineSize
    cooldownTicks = 0
    reloadTicks = nil
    bufferedPressTicks = 0
    spread = 0
    shotTick = nil
    hitTick = nil
    enemies = []
    impacts = []
    phase = .playing
    waveIndex = 0
    waveActive = false
    unspawned = tunables.waves[0].enemyCount
    waveDelayTicks = Self.ticks(tunables.openingDelay)
    spawnDelayTicks = 0
    navigationTick = 0
    navigation.forgetGoal()
    updateSnapshot()
  }

  public mutating func step(_ input: InputFrame) -> [GameEvent] {
    var events: [GameEvent] = []
    tick += 1
    if phase == .playing {
      (yaw, pitch) = Look.applying(input.look, yaw: yaw, pitch: pitch)
      movePlayer(input)
      updateWeapon(input, &events)
      updateWaves(&events)
    } else if isAirborne {
      // A match decided in mid-air still lands, with no further say from the input.
      movePlayer(InputFrame())
    } else {
      velocity = .zero
    }
    updateEnemies(&events)
    let lifetime = Self.ticks(tunables.impactLifetime)
    impacts.removeAll { tick - $0.tick >= lifetime }
    updateSnapshot()
    return events
  }

  // MARK: - Player

  private mutating func movePlayer(_ input: InputFrame) {
    var move = input.move
    let length = simd_length(move)
    if length > 1 { move /= length }
    let sprinting = input.sprint && move.y > 0.5
    var speed = sprinting ? tunables.sprintSpeed : tunables.walkSpeed
    let wadeDepth = world.level.waterLevel - position.y
    if wadeDepth > 0, world.level.maximumWadeDepth > 0 {
      let amount = min(wadeDepth / world.level.maximumWadeDepth, 1)
      speed *= lerp(1, tunables.wadingSpeedFactor, amount)
    }
    let direction = Look.right(yaw: yaw) * move.x + Look.forward(yaw: yaw, pitch: 0) * move.y
    let target = direction * speed
    let rate = move == .zero ? tunables.deceleration : tunables.acceleration
    let change = target - SIMD3(velocity.x, 0, velocity.z)
    let limit = rate * Float(Conventions.tickDuration)
    let flat = SIMD3(velocity.x, 0, velocity.z)
    let next = simd_length(change) <= limit ? target : flat + simd_normalize(change) * limit
    velocity = SIMD3(next.x, velocity.y, next.z)

    let dt = Float(Conventions.tickDuration)
    let start = position
    // Out of anything overlapped first, so that the push does not count as speed.
    let free = world.move(from: start, by: .zero, body: .player, airborne: &isAirborne)
    var moved = world.move(
      from: free, by: SIMD2(velocity.x, velocity.z) * dt, body: .player, airborne: &isAirborne)
    let asked = simd_length(SIMD2(velocity.x, velocity.z))
    var fall = velocity.y
    if isAirborne {
      fall -= Conventions.gravity * dt
      moved.y += fall * dt
      // With the feet of the tick's start, so that nothing fallen through is missed.
      let ground = world.ground(SIMD2(moved.x, moved.z), feet: start.y)
      if moved.y <= ground {
        moved.y = ground
        isAirborne = false
      }
    }
    // Keep only the speed actually achieved, so that walls absorb the rest, and never more
    // than was asked for, so that a push out of the way does not become momentum.
    var achieved = SIMD2(moved.x - free.x, moved.z - free.z) / dt
    let got = simd_length(achieved)
    if got > asked { achieved *= asked / got }
    velocity = SIMD3(achieved.x, isAirborne ? fall : 0, achieved.y)
    position = moved
  }

  // MARK: - Weapon

  private mutating func updateWeapon(_ input: InputFrame, _ events: inout [GameEvent]) {
    let eye = position + SIMD3(0, ActorMetrics.playerEyeHeight, 0)
    spread = max(spread - tunables.spreadRecovery * Float(Conventions.tickDuration), 0)
    if cooldownTicks > 0 { cooldownTicks -= 1 }
    if input.firePressed {
      bufferedPressTicks = Self.ticks(tunables.firePressBuffer)
    } else if bufferedPressTicks > 0 {
      bufferedPressTicks -= 1
    }

    if let remaining = reloadTicks {
      if remaining > 1 {
        reloadTicks = remaining - 1
        return
      }
      reloadTicks = nil
      ammo = tunables.magazineSize
      events.append(.reloadFinished(position: eye))
    }
    if input.reload, ammo < tunables.magazineSize {
      startReload(eye, &events)
      return
    }
    guard cooldownTicks == 0, input.fireHeld || input.firePressed || bufferedPressTicks > 0
    else { return }
    bufferedPressTicks = 0
    guard ammo > 0 else {
      events.append(.dryFired(position: eye))
      startReload(eye, &events)
      return
    }
    shoot(from: eye, &events)
  }

  private mutating func startReload(_ eye: SIMD3<Float>, _ events: inout [GameEvent]) {
    reloadTicks = max(Self.ticks(tunables.reloadDuration), 1)
    bufferedPressTicks = 0
    events.append(.reloadStarted(position: eye))
  }

  private mutating func shoot(from eye: SIMD3<Float>, _ events: inout [GameEvent]) {
    ammo -= 1
    cooldownTicks = Self.ticks(tunables.fireInterval)
    shotTick = tick
    events.append(.shotFired(position: eye))

    var direction = Look.forward(yaw: yaw, pitch: pitch)
    let angle = random.float(in: 0...(2 * .pi))
    let amount = random.nextUnitFloat() * spread
    let right = Look.right(yaw: yaw)
    let up = simd_cross(right, direction)
    direction = simd_normalize(direction + (right * cos(angle) + up * sin(angle)) * amount)
    spread = min(spread + tunables.spreadPerShot, tunables.maximumSpread)

    let surfaceHit = world.raycast(origin: eye, direction: direction, range: tunables.weaponRange)
    var nearest = surfaceHit?.distance ?? tunables.weaponRange
    var target: Int?
    for (index, enemy) in enemies.enumerated() where enemy.activity != .dying {
      guard
        let hit = CollisionWorld.cylinderHit(
          base: enemy.position, radius: ActorMetrics.enemyRadius,
          height: ActorMetrics.enemyHeight, origin: eye, direction: direction),
        hit.distance < nearest
      else { continue }
      nearest = hit.distance
      target = index
    }

    let point = eye + direction * nearest
    if let target {
      damage(target, at: point, &events)
    } else if let surfaceHit {
      impacts.append(
        Impact(
          state: ImpactState(
            id: makeID(), position: point, normal: surfaceHit.normal, surface: surfaceHit.surface),
          tick: tick))
      if impacts.count > tunables.maximumImpacts { impacts.removeFirst() }
      events.append(
        .impact(position: point, normal: surfaceHit.normal, surface: surfaceHit.surface))
    }
  }

  private mutating func damage(
    _ index: Int, at point: SIMD3<Float>, _ events: inout [GameEvent]
  ) {
    let isHead = point.y - enemies[index].position.y >= tunables.headHeight
    enemies[index].health -= tunables.weaponDamage * (isHead ? tunables.headDamageFactor : 1)
    enemies[index].hitTick = tick
    hitTick = tick
    let id = enemies[index].id
    events.append(.enemyHit(id: id, position: point))
    if enemies[index].health <= 0 {
      enemies[index].health = 0
      enemies[index].activity = .dying
      enemies[index].activityTicks = 0
      events.append(.enemyDestroyed(id: id, position: enemies[index].position))
    }
  }

  // MARK: - Waves

  private var livingEnemies: Int {
    enemies.count { $0.activity != .dying }
  }

  private mutating func updateWaves(_ events: inout [GameEvent]) {
    if !waveActive {
      if waveDelayTicks > 0 {
        waveDelayTicks -= 1
        return
      }
      if unspawned == 0 {
        waveIndex += 1
        unspawned = tunables.waves[waveIndex].enemyCount
      }
      waveActive = true
      spawnDelayTicks = 0
      events.append(.waveStarted(number: waveIndex + 1))
    }

    if spawnDelayTicks > 0 { spawnDelayTicks -= 1 }
    if unspawned > 0, spawnDelayTicks == 0, livingEnemies < tunables.maximumLivingEnemies {
      spawnEnemy(&events)
    }

    if unspawned == 0, livingEnemies == 0 {
      waveActive = false
      events.append(.waveCleared(number: waveIndex + 1))
      if waveIndex == tunables.waves.count - 1 {
        phase = .won
        events.append(.matchWon)
      } else {
        health = min(health + tunables.waveClearHeal, tunables.playerHealth)
        waveDelayTicks = Self.ticks(tunables.intermission)
      }
    }
  }

  private mutating func spawnEnemy(_ events: inout [GameEvent]) {
    var spawns = world.level.enemySpawns
    if spawns.isEmpty {
      let spawn = world.level.playerSpawn
      let ahead = spawn.position + Look.forward(yaw: spawn.yaw, pitch: 0) * 15
      spawns = [SpawnPoint(position: ahead)]
    }
    func playerDistance(_ spawn: SpawnPoint) -> Float {
      simd_distance(SIMD2(spawn.position.x, spawn.position.z), SIMD2(position.x, position.z))
    }
    func isFree(_ spawn: SpawnPoint) -> Bool {
      let place = feet(of: spawn)
      return enemies.allSatisfy {
        abs($0.position.y - place.y) >= ActorMetrics.enemyHeight
          || simd_distance(SIMD2($0.position.x, $0.position.z), SIMD2(place.x, place.z))
            >= ActorMetrics.enemyRadius * 2
      }
    }
    // How far each has to walk, which on several floors says far more than how far it is.
    let goal = goalPosition
    if navigation.isStale(for: goal) { setNavigationGoal(goal) }
    let walks = spawns.map { navigation.walkingDistance(from: feet(of: $0)) ?? .infinity }
    func isOnPlayersFloor(_ spawn: SpawnPoint) -> Bool {
      abs(feet(of: spawn).y - goal.y) <= tunables.spawnLevelHeight
    }
    /// Sorts by the walk; where no path says, by floor and then by distance.
    func rank(_ index: Int) -> (Float, Int, Float, Int) {
      let spawn = spawns[index]
      return (walks[index], isOnPlayersFloor(spawn) ? 0 : 1, playerDistance(spawn), index)
    }
    let free = spawns.indices.filter { isFree(spawns[$0]) }
    var choices = free.filter { playerDistance(spawns[$0]) >= tunables.minimumSpawnDistance }
    let near = choices.filter { walks[$0] <= tunables.maximumSpawnDistance }
    let level = near.filter { isOnPlayersFloor(spawns[$0]) }
    if !level.isEmpty {
      choices = level
    } else if !near.isEmpty {
      choices = near
    } else if choices.count > Self.fallbackSpawns {
      // None close by: take from the few nearest.
      choices = Array(choices.sorted { rank($0) < rank($1) }.prefix(Self.fallbackSpawns))
    }
    if choices.isEmpty {
      // Take the farthest free point; if all are taken, try again next tick.
      guard
        let farthest = free.max(by: {
          playerDistance(spawns[$0]) < playerDistance(spawns[$1])
        })
      else { return }
      choices = [farthest]
    }
    let spawn = spawns[choices[random.int(below: choices.count)]]
    let place = feet(of: spawn)
    let wave = tunables.waves[waveIndex]
    let enemy = Enemy(
      id: makeID(), position: place, yaw: Look.yaw(facing: position - place),
      health: tunables.enemyHealth,
      // A little variety keeps a group from moving as one.
      speed: wave.enemySpeed * random.float(in: 0.9...1.1))
    enemies.append(enemy)
    unspawned -= 1
    spawnDelayTicks = Self.ticks(wave.spawnInterval)
    events.append(.enemySpawned(id: enemy.id, position: place))
  }

  private func feet(of spawn: SpawnPoint) -> SIMD3<Float> {
    let point = SIMD2(spawn.position.x, spawn.position.z)
    return SIMD3(point.x, world.ground(point, feet: spawn.position.y), point.y)
  }

  /// The ground under the player, which is where enemies head for.
  private var goalPosition: SIMD3<Float> {
    let point = SIMD2(position.x, position.z)
    return SIMD3(point.x, world.ground(point, feet: position.y), point.y)
  }

  // MARK: - Enemies

  private mutating func updateEnemies(_ events: inout [GameEvent]) {
    let goal = goalPosition
    if phase == .playing, !enemies.isEmpty, tick >= navigationTick, navigation.isStale(for: goal) {
      setNavigationGoal(goal)
      navigationTick = tick + 10
    }

    for index in enemies.indices {
      enemies[index].activityTicks += 1
      let activity = enemies[index].activity
      let elapsed = enemies[index].activityTicks
      guard activity != .dying, phase == .playing else { continue }

      let offset = position - enemies[index].position
      let distance = simd_length(SIMD2(offset.x, offset.z))
      switch activity {
      case .spawning:
        if elapsed >= Self.ticks(tunables.spawnDuration) { begin(.chasing, index) }
      case .chasing:
        if distance <= tunables.attackRange, abs(offset.y) <= tunables.attackHeight,
          canReach(enemies[index])
        {
          begin(.attacking, index)
        } else {
          chase(index, goal: goal)
        }
      case .attacking:
        enemies[index].yaw = Look.yaw(facing: offset)
        if elapsed == Self.ticks(tunables.attackWindup) {
          strike(index, distance: distance, &events)
        }
        if elapsed >= Self.ticks(tunables.attackDuration) { begin(.chasing, index) }
      case .dying:
        break
      }
    }
    separateEnemies()
    let dyingTicks = Self.ticks(tunables.dyingDuration)
    func isSpent(_ enemy: Enemy) -> Bool {
      enemy.activity == .dying && enemy.activityTicks >= dyingTicks
    }
    for enemy in enemies where isSpent(enemy) {
      events.append(.enemyExploded(id: enemy.id, position: enemy.position))
    }
    enemies.removeAll(where: isSpent)
  }

  private mutating func setNavigationGoal(_ goal: SIMD3<Float>) {
    navigation.setGoal(
      goal, attackRange: tunables.attackRange, attackHeight: tunables.attackHeight, world: world)
  }

  private mutating func begin(_ activity: EnemyActivity, _ index: Int) {
    enemies[index].activity = activity
    enemies[index].activityTicks = 0
  }

  /// Whether nothing solid lies between an enemy and the player.
  private func canReach(_ enemy: Enemy) -> Bool {
    let chest = SIMD3<Float>(0, 1.2, 0)
    return world.isVisible(position + chest, from: enemy.position + chest)
  }

  private mutating func strike(_ index: Int, distance: Float, _ events: inout [GameEvent]) {
    let enemy = enemies[index]
    events.append(.enemyAttacked(id: enemy.id, position: enemy.position))
    guard phase == .playing, distance <= tunables.attackRange + tunables.attackReachMargin,
      abs(position.y - enemy.position.y) <= tunables.attackHeight, canReach(enemy)
    else { return }
    health = max(health - tunables.attackDamage, 0)
    damagedTick = tick
    damageSource = enemy.position
    events.append(.playerDamaged(amount: tunables.attackDamage, source: enemy.position))
    if health == 0 {
      phase = .lost
      // Someone falling goes on falling.
      if !isAirborne { velocity = .zero }
      events.append(.playerDied(position: position))
      events.append(.matchLost)
    }
  }

  private mutating func chase(_ index: Int, goal: SIMD3<Float>) {
    let enemy = enemies[index]
    let from = SIMD2(enemy.position.x, enemy.position.z)
    let flatGoal = SIMD2(goal.x, goal.z)
    let target =
      simd_distance(from, flatGoal) < Self.directChaseRange
        && navigation.hasClearLine(from: enemy.position, to: goal, world: world)
      ? flatGoal : navigation.waypoint(from: enemy.position, world: world) ?? flatGoal
    let offset = target - from
    let distance = simd_length(offset)
    guard distance > 1e-4 else { return }
    let direction = offset / distance
    var speed = enemy.speed
    if let hit = enemy.hitTick, tick - hit < Self.ticks(tunables.staggerDuration) {
      speed *= tunables.staggerSpeedFactor
    }
    let step = min(speed * Float(Conventions.tickDuration), distance)
    enemies[index].position = world.walk(
      from: enemy.position, by: direction * step, body: .enemy)
    let desired = Look.yaw(facing: SIMD3(direction.x, 0, direction.y))
    enemies[index].yaw = lerpAngle(enemy.yaw, desired, 0.2)
  }

  /// Keeps living enemies out of each other and out of the player.
  private mutating func separateEnemies() {
    guard phase == .playing else { return }
    for index in enemies.indices where enemies[index].activity != .dying {
      var push = SIMD2<Float>.zero
      let here = SIMD2(enemies[index].position.x, enemies[index].position.z)
      for other in enemies.indices where other != index && enemies[other].activity != .dying {
        guard overlapsInHeight(enemies[index].position, enemies[other].position) else { continue }
        let offset = here - SIMD2(enemies[other].position.x, enemies[other].position.z)
        push += overlapPush(offset, reach: ActorMetrics.enemyRadius * 2) * 0.5
      }
      if overlapsInHeight(enemies[index].position, position) {
        push += overlapPush(
          here - SIMD2(position.x, position.z),
          reach: ActorMetrics.enemyRadius + ActorMetrics.playerRadius)
      }
      guard push != .zero else { continue }
      enemies[index].position = world.walk(from: enemies[index].position, by: push, body: .enemy)
    }
  }

  private func overlapsInHeight(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Bool {
    abs(a.y - b.y) < ActorMetrics.enemyHeight
  }

  private func overlapPush(_ offset: SIMD2<Float>, reach: Float) -> SIMD2<Float> {
    let distance = simd_length(offset)
    guard distance < reach else { return .zero }
    let direction = distance > 1e-5 ? offset / distance : SIMD2(1, 0)
    return direction * (reach - distance)
  }

  // MARK: - Snapshot

  private mutating func makeID() -> EntityID {
    nextID += 1
    return nextID
  }

  private static func ticks(_ seconds: Float) -> Int {
    Int((Double(seconds) / Conventions.tickDuration).rounded())
  }

  private func age(since start: Int?) -> Float {
    guard let start else { return Conventions.neverAge }
    return Float(Double(tick - start) * Conventions.tickDuration)
  }

  private mutating func updateSnapshot() {
    let reloadTotal = Float(max(Self.ticks(tunables.reloadDuration), 1))
    snapshot = WorldSnapshot(
      epoch: epoch,
      tick: UInt64(tick),
      player: PlayerState(
        position: position, velocity: velocity, yaw: yaw, pitch: pitch, health: health,
        maximumHealth: tunables.playerHealth, secondsSinceDamaged: age(since: damagedTick),
        damageSource: damageSource, isAirborne: isAirborne),
      weapon: WeaponState(
        ammo: ammo, magazineSize: tunables.magazineSize,
        reloadProgress: reloadTicks.map { 1 - Float($0) / reloadTotal },
        secondsSinceShot: age(since: shotTick), secondsSinceHit: age(since: hitTick)),
      enemies: enemies.map {
        EnemyState(
          id: $0.id, position: $0.position, yaw: $0.yaw,
          health: $0.health / tunables.enemyHealth, activity: $0.activity,
          activityTime: Float(Double($0.activityTicks) * Conventions.tickDuration),
          secondsSinceHit: age(since: $0.hitTick))
      },
      impacts: impacts.map {
        var state = $0.state
        state.age = age(since: $0.tick)
        return state
      },
      match: MatchState(
        phase: phase, wave: waveIndex + 1, waveCount: tunables.waves.count,
        enemiesRemaining: unspawned + livingEnemies))
  }
}
