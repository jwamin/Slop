import FMShaderTypes
import simd

extension FMSkyParameters {
  /// A clear afternoon sky.
  public static var clearDay: FMSkyParameters {
    FMSkyParameters(
      sunDirection: simd_normalize(SIMD3(0.4, 0.7, 0.3)),
      sunColor: SIMD3(1, 0.95, 0.85),
      zenithColor: SIMD3(0.12, 0.3, 0.65),
      horizonColor: SIMD3(0.6, 0.72, 0.85),
      ambientColor: SIMD3(0.2, 0.25, 0.32),
      sunIntensity: 4
    )
  }
}

extension FMWaterParameters {
  /// Creates water parameters from at most `FM_MAX_WAVES` waves; extra waves are ignored.
  public init(
    waves: [FMWave], shallowColor: SIMD3<Float>, deepColor: SIMD3<Float>,
    foamColor: SIMD3<Float>, absorptionDepth: Float, foamDepth: Float, wetSandHeight: Float
  ) {
    self.init()
    let count = min(waves.count, Int(FM_MAX_WAVES))
    withUnsafeMutableBytes(of: &self.waves) { bytes in
      let destination = bytes.bindMemory(to: FMWave.self)
      for index in 0..<count {
        destination[index] = waves[index]
      }
    }
    self.waveCount = UInt32(count)
    self.shallowColor = shallowColor
    self.deepColor = deepColor
    self.foamColor = foamColor
    self.absorptionDepth = absorptionDepth
    self.foamDepth = foamDepth
    self.wetSandHeight = wetSandHeight
  }

  /// Small waves rolling towards +z, for a shore with the sea on its -z (north) side.
  ///
  /// The waves are plane waves, so a level using these puts its playable beach that way
  /// round. A level with another coastline sets its own wave directions, towards land.
  public static var gentleSurf: FMWaterParameters {
    FMWaterParameters(
      waves: [
        FMWave(
          direction: SIMD2(0, 1), amplitude: 0.18, wavelength: 9, speed: 2.2, steepness: 0.4),
        FMWave(
          direction: simd_normalize(SIMD2(0.5, 1)), amplitude: 0.07, wavelength: 4,
          speed: 1.6, steepness: 0.3),
      ],
      shallowColor: SIMD3(0.1, 0.45, 0.45),
      deepColor: SIMD3(0.01, 0.08, 0.14),
      foamColor: SIMD3(0.85, 0.9, 0.9),
      absorptionDepth: 4,
      foamDepth: 0.25,
      wetSandHeight: 0.35
    )
  }
}

extension FMShockwaveList {
  /// Creates a list of at most `FM_MAX_SHOCKWAVES` shockwaves; extra ones are ignored.
  public init(_ waves: [FMShockwave]) {
    self.init()
    let count = min(waves.count, Int(FM_MAX_SHOCKWAVES))
    withUnsafeMutableBytes(of: &self.waves) { bytes in
      let destination = bytes.bindMemory(to: FMShockwave.self)
      for index in 0..<count {
        destination[index] = waves[index]
      }
    }
    self.count = UInt32(count)
  }
}
