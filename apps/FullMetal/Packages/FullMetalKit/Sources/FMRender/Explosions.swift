import FMCore
import FMShaderTypes
import simd

/// The power cell explosions still showing: shockwave, light and debris of each.
///
/// Everything follows from a blast's age in `RenderFrame.time`, so it looks the same at every
/// frame rate and holds still while the game is paused.
struct Explosions {
  /// One fragment of a destroyed enemy at one moment.
  struct Fragment {
    var enemy: EntityID
    var index: Int
    var transform: simd_float4x4
    /// 0...1, as `FMInstanceUniforms.highlight`.
    var heat: Float
  }

  private struct Blast {
    var enemy: EntityID
    var feet: SIMD3<Float>
    var start: Double
    /// Planned when the blast starts, so that no frame asks the level anything.
    var pieces: [Piece]

    var center: SIMD3<Float> { feet + SIMD3(0, Explosions.cellHeight, 0) }
  }

  /// The flight of one fragment, from the start of its blast to where it comes to rest.
  private struct Piece {
    var origin: SIMD3<Float>
    var velocity: SIMD3<Float>
    var axis: SIMD3<Float>
    var spin: Float
    var size: Float
    /// Seconds in the air; infinite if it is still falling when the debris goes.
    var landing = Float.infinity
    /// Height of its centre once it has landed.
    var rest: Float = 0

    func position(after time: Float) -> SIMD3<Float> {
      var position = origin + velocity * time
      position.y -= 0.5 * Conventions.gravity * time * time
      return position
    }
  }

  /// Height of the power cell above an enemy's feet.
  static let cellHeight: Float = 1.25
  static let shockwaveDuration: Float = 0.75
  static let shockwaveRadius: Float = 2.5
  static let lightDuration: Float = 0.35
  static let debrisDuration: Float = 1.6
  static let fragmentCount = 18
  /// Seconds before the blast in which the cell glows.
  static let overloadDuration: Float = 0.1

  /// Height of a resting fragment's centre above the ground.
  private static let restHeight: Float = 0.06
  /// Seconds between the points of a flight at which the ground is looked up.
  private static let flightStep: Float = 1 / 30
  /// Farther than any fragment gets from the feet, in plan.
  private static let reach: Float = 11

  private static let lightColor = InkColor(c: 0, m: 22, y: 64, k: 0).linear

  /// Oldest first.
  private var blasts: [Blast] = []
  /// Feet of the enemies that were dying in the previous frame.
  private var dying: [EntityID: SIMD3<Float>] = [:]

  /// Starts a blast for each dying enemy that has left the snapshot, and drops old ones.
  ///
  /// Start from a fresh value when the snapshot's `epoch` changes. Without a `level` the
  /// debris lands on a flat floor at the enemy's feet.
  mutating func advance(enemies: [EnemyState], time: Double, level: LevelData? = nil) {
    var present: Set<EntityID> = []
    var nowDying: [EntityID: SIMD3<Float>] = [:]
    for enemy in enemies {
      present.insert(enemy.id)
      if enemy.activity == .dying { nowDying[enemy.id] = enemy.position }
    }
    for id in dying.keys.filter({ !present.contains($0) }).sorted() {
      if let feet = dying[id] {
        let pieces = Self.pieces(of: id, feet: feet, level: level)
        blasts.append(Blast(enemy: id, feet: feet, start: time, pieces: pieces))
      }
    }
    dying = nowDying
    blasts.removeAll { Float(time - $0.start) >= Self.debrisDuration }
  }

  /// The glow of an enemy's cell just before it blows, 0...1.
  static func overload(_ enemy: EnemyState) -> Float {
    guard enemy.activity == .dying else { return 0 }
    let start = Conventions.enemyDyingDuration - overloadDuration
    return simd_clamp((enemy.activityTime - start) / overloadDuration, 0, 1)
  }

  /// The shockwaves to distort the picture with, the newest `FM_MAX_SHOCKWAVES` of them.
  func shockwaves(time: Double) -> [FMShockwave] {
    let live = blasts.compactMap { blast -> FMShockwave? in
      let age = Float(time - blast.start) / Self.shockwaveDuration
      guard age >= 0, age < 1 else { return nil }
      let left = 1 - age
      return FMShockwave(
        center: blast.center,
        radius: 0.25 + (Self.shockwaveRadius - 0.25) * (1 - pow(left, 2.5)),
        width: 0.28 + 0.35 * age, strength: left)
    }
    return Array(live.suffix(Int(FM_MAX_SHOCKWAVES)))
  }

  /// A brief light at each new blast, newest first.
  func lights(time: Double, intensity: Float) -> [FMPointLight] {
    blasts.reversed().compactMap { blast in
      let left = 1 - Float(time - blast.start) / Self.lightDuration
      guard left > 0, left <= 1 else { return nil }
      return FMPointLight(
        position: blast.center, color: Self.lightColor, radius: 9,
        intensity: intensity * left * left)
    }
  }

  /// Where the debris is now. It flies, falls, and comes to rest on the ground below it.
  func fragments(time: Double) -> [Fragment] {
    blasts.flatMap { blast -> [Fragment] in
      let age = Float(time - blast.start)
      let shrink = simd_clamp((Self.debrisDuration - age) / 0.4, 0, 1)
      let heat = simd_clamp(1 - age / 0.45, 0, 1)
      return blast.pieces.enumerated().map { index, piece in
        let flight = min(age, piece.landing)
        var position = piece.position(after: flight)
        if age >= piece.landing { position.y = piece.rest }
        let transform =
          simd_float4x4(translation: position)
          * simd_float4x4(simd_quatf(angle: piece.spin * flight, axis: piece.axis))
          * simd_float4x4(scale: SIMD3(repeating: piece.size * shrink))
        return Fragment(enemy: blast.enemy, index: index, transform: transform, heat: heat)
      }
    }
  }

  private static func pieces(
    of enemy: EntityID, feet: SIMD3<Float>, level: LevelData?
  ) -> [Piece] {
    // Only the slabs a fragment could reach. Rails are not ground, so debris passes them.
    let near = (level?.slabs ?? []).filter { slab in
      slab.isWalkable && slab.minimum.x <= feet.x + reach && slab.maximum.x >= feet.x - reach
        && slab.minimum.y <= feet.z + reach && slab.maximum.y >= feet.z - reach
    }
    // As `LevelData.groundHeight(x:z:feet:)`, over those slabs.
    func ground(under point: SIMD3<Float>, from height: Float) -> Float {
      guard let level else { return feet.y }
      return near.reduce(level.terrain.height(x: point.x, z: point.z)) { ground, slab in
        max(ground, slab.support(x: point.x, z: point.z, feet: height) ?? ground)
      }
    }

    var random = SeededGenerator(seed: UInt64(enemy) &+ 0x5EED)
    return (0..<fragmentCount).map { index in
      // Spread evenly round, so that no side is bare.
      let turn = (Float(index) + random.float(in: 0...1)) / Float(fragmentCount) * 2 * .pi
      let rise = random.float(in: -0.2...1.2)
      let speed = random.float(in: 2.5...6.5)
      let direction = SIMD3(cos(rise) * cos(turn), sin(rise), cos(rise) * sin(turn))
      let origin =
        feet
        + SIMD3(
          random.float(in: -0.2...0.2), random.float(in: 0.6...1.6),
          random.float(in: -0.2...0.2))
      let axis = simd_normalize(
        SIMD3(random.float(in: -1...1), random.float(in: -1...1), random.float(in: 0.1...1)))
      var piece = Piece(
        origin: origin, velocity: direction * speed, axis: axis,
        spin: random.float(in: 5...18), size: random.float(in: 0.7...1.4))

      // Follow the flight until it meets a surface that was below it a step earlier.
      var time: Float = 0
      var bottom = origin.y - restHeight
      while time < debrisDuration {
        let next = time + flightStep
        let point = piece.position(after: next)
        let surface = ground(under: point, from: bottom)
        if point.y - restHeight <= surface {
          let above = max(bottom - surface, 0)
          let fallen = above / max(above + surface - (point.y - restHeight), .ulpOfOne)
          piece.landing = time + flightStep * fallen
          piece.rest = surface + restHeight
          break
        }
        time = next
        bottom = point.y - restHeight
      }
      return piece
    }
  }
}
