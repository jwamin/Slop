import simd

/// Where the large pieces of the island are.
///
/// The island is round, with the ring building at its centre and a garden inside the ring. An
/// angle on it is measured from north (-z), positive towards east (+x).
enum Layout {
  /// Height of the building's floor, the forecourt and the garden.
  static let floorY: Float = 2.4
  static let waterLevel: Float = 0

  static let ringCenter = SIMD2<Float>(0, 60)
  /// Glazing line facing the garden.
  static let innerRadius: Float = 63
  /// Glazing line facing the sea.
  static let outerRadius: Float = 79
  /// Mean distance from the centre to the waterline; the coast wanders about it.
  static let coastRadius: Float = 114

  /// Bays all the way round. A multiple of four, so that each quarter is alike.
  static let bayCount = 56
  static var baysPerQuarter: Int { bayCount / 4 }
  static var bayAngle: Float { 2 * .pi / Float(bayCount) }
  /// Half the angle of the three bays that form a full-height atrium.
  static var atriumHalfAngle: Float { bayAngle * 1.5 }
  /// The atria stand at the four quarters: north, east, south and west.
  static let quarters: [Float] = [0, .pi / 2, .pi, 3 * .pi / 2]

  static let groundStorey: Float = 4.8
  static let upperStorey: Float = 3.8
  static var roofY: Float { floorY + groundStorey + 2 * upperStorey }

  /// The walking surface of each floor: 0 the ground, 1 and 2 the upper storeys, 3 the roof.
  static func levelHeight(_ level: Int) -> Float {
    level == 0 ? floorY : floorY + groundStorey + Float(level - 1) * upperStorey + 0.2
  }

  /// The radii a wing's deck reaches from and to; the roof's reaches farther.
  static func deckRadii(_ level: Int) -> ClosedRange<Float> {
    level == 3 ? (innerRadius - 2.4)...(outerRadius + 3) : (innerRadius - 1.6)...(outerRadius + 2)
  }

  static let pondRadius: Float = 10.5
  /// The round glass pavilion in the garden.
  static let pavilionAngle: Float = 0.875 * .pi
  static let pavilionDistance: Float = 45.5
  static let pavilionRadius: Float = 6.5

  /// Where a bay lies from the middle of the nearest atrium: -7...6, with -1...1 the atrium.
  static func bayOffset(_ bay: Int) -> Int {
    let half = baysPerQuarter / 2
    return ((bay + half) % baysPerQuarter + baysPerQuarter) % baysPerQuarter - half
  }

  static func isAtrium(_ bay: Int) -> Bool { abs(bayOffset(bay)) <= 1 }

  /// Angle of the start of a bay. Bay 0 is the middle of the northern atrium.
  static func bayStart(_ bay: Int) -> Float { (Float(bay) - 0.5) * bayAngle }

  /// World position at `angle` and `radius` on the ring.
  static func ring(_ angle: Float, _ radius: Float, _ y: Float) -> SIMD3<Float> {
    SIMD3(ringCenter.x + radius * sin(angle), y, ringCenter.y - radius * cos(angle))
  }

  /// Angle and distance from the centre of the ring.
  static func polar(x: Float, z: Float) -> (angle: Float, radius: Float) {
    let offset = SIMD2(x, z) - ringCenter
    return (atan2(offset.x, -offset.y), simd_length(offset))
  }

  /// Yaw that turns a box's +x along the ring and its +z towards the ring's centre.
  static func tangentYaw(_ angle: Float) -> Float { -angle }

  /// Where enemies appear on the upper floors and the roof: in the wings either side of each
  /// atrium, by floor.
  static let upperSpawns: [(level: Int, position: SIMD2<Float>)] = quarters.flatMap { turn in
    [(1, -5, 71), (2, 5, 71), (3, -4, 70)].map { (level: Int, bays: Float, radius: Float) in
      let p = ring(turn + bays * bayAngle, radius, 0)
      return (level, SIMD2(p.x, p.z))
    }
  }

  /// Where enemies appear: round the whole ring, in the garden, the building and the beach,
  /// so that some are near wherever the player is. As `(x, z)`.
  static let enemySpawns: [SIMD2<Float>] = {
    // One quarter, about its atrium: (angle, radius).
    let quarter: [(Float, Float)] = [
      (0, 73), (-0.339, 72.1), (0.339, 72.1), (-0.322, 94.9), (0.322, 94.9), (-0.115, 52.3),
      (0.115, 52.3), (0.785, 28),
    ]
    return quarters.flatMap { turn in
      quarter.map { angle, radius in
        let p = ring(turn + angle, radius, 0)
        return SIMD2(p.x, p.z)
      }
    }
  }()
}
