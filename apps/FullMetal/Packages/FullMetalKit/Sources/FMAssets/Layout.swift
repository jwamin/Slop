import simd

/// Where the large pieces of the slice are.
///
/// The ring is centred south of the slice. An angle on it is measured from north (-z),
/// positive towards east (+x).
enum Layout {
  /// Height of the building's floor, the forecourt and the courtyard.
  static let floorY: Float = 2.4
  static let waterLevel: Float = 0

  static let ringCenter = SIMD2<Float>(0, 60)
  /// Glazing line facing the courtyard.
  static let innerRadius: Float = 63
  /// Glazing line facing the sea.
  static let outerRadius: Float = 79
  static let bayCount = 11
  static let bayAngle: Float = 6.5 * .pi / 180
  static var halfAngle: Float { bayAngle * Float(bayCount) / 2 }
  /// Half the angle of the three bays that form the full-height atrium.
  static var atriumHalfAngle: Float { bayAngle * 1.5 }

  static let groundStorey: Float = 4.8
  static let upperStorey: Float = 3.8
  static var roofY: Float { floorY + groundStorey + 2 * upperStorey }

  /// Angle of the start of a bay.
  static func bayStart(_ bay: Int) -> Float { -halfAngle + Float(bay) * bayAngle }

  /// World position at `angle` and `radius` on the ring.
  static func ring(_ angle: Float, _ radius: Float, _ y: Float) -> SIMD3<Float> {
    SIMD3(ringCenter.x + radius * sin(angle), y, ringCenter.y - radius * cos(angle))
  }

  /// Yaw that turns a box's +x along the ring and its +z towards the ring's centre.
  static func tangentYaw(_ angle: Float) -> Float { -angle }
}
