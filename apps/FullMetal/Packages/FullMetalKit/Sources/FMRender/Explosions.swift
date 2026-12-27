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

    var center: SIMD3<Float> { feet + SIMD3(0, Explosions.cellHeight, 0) }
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

  private static let lightColor = InkColor(c: 0, m: 22, y: 64, k: 0).linear

  /// Oldest first.
  private var blasts: [Blast] = []
  /// Feet of the enemies that were dying in the previous frame.
  private var dying: [EntityID: SIMD3<Float>] = [:]

  /// Starts a blast for each dying enemy that has left the snapshot, and drops old ones.
  ///
  /// Start from a fresh value when the snapshot's `epoch` changes.
  mutating func advance(enemies: [EnemyState], time: Double) {
    var present: Set<EntityID> = []
    var nowDying: [EntityID: SIMD3<Float>] = [:]
    for enemy in enemies {
      present.insert(enemy.id)
      if enemy.activity == .dying { nowDying[enemy.id] = enemy.position }
    }
    for id in dying.keys.filter({ !present.contains($0) }).sorted() {
      if let feet = dying[id] { blasts.append(Blast(enemy: id, feet: feet, start: time)) }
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

  /// Where the debris is now. It flies, falls, and comes to rest at the enemy's feet height.
  func fragments(time: Double) -> [Fragment] {
    blasts.flatMap { blast -> [Fragment] in
      let age = Float(time - blast.start)
      var random = SeededGenerator(seed: UInt64(blast.enemy) &+ 0x5EED)
      let shrink = simd_clamp((Self.debrisDuration - age) / 0.4, 0, 1)
      let heat = simd_clamp(1 - age / 0.45, 0, 1)
      return (0..<Self.fragmentCount).map { index in
        // Spread evenly round, so that no side is bare.
        let turn =
          (Float(index) + random.float(in: 0...1)) / Float(Self.fragmentCount) * 2 * .pi
        let rise = random.float(in: -0.2...1.2)
        let speed = random.float(in: 2.5...6.5)
        let direction = SIMD3(cos(rise) * cos(turn), sin(rise), cos(rise) * sin(turn))
        let origin =
          blast.feet
          + SIMD3(
            random.float(in: -0.2...0.2), random.float(in: 0.6...1.6),
            random.float(in: -0.2...0.2))
        let velocity = direction * speed
        let axis = simd_normalize(
          SIMD3(random.float(in: -1...1), random.float(in: -1...1), random.float(in: 0.1...1)))
        let spin = random.float(in: 5...18)
        let size = random.float(in: 0.7...1.4)

        // The time it reaches the floor, from height + vertical speed - gravity.
        let height = origin.y - blast.feet.y - 0.06
        let gravity = Conventions.gravity
        let landing =
          (velocity.y + (velocity.y * velocity.y + 2 * gravity * max(height, 0)).squareRoot())
          / gravity
        let flight = min(age, landing)
        var position = origin + velocity * flight
        position.y -= 0.5 * gravity * flight * flight
        let transform =
          simd_float4x4(translation: position)
          * simd_float4x4(simd_quatf(angle: spin * flight, axis: axis))
          * simd_float4x4(scale: SIMD3(repeating: size * shrink))
        return Fragment(enemy: blast.enemy, index: index, transform: transform, heat: heat)
      }
    }
  }
}
