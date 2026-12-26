import FMShaderTypes
import simd

/// The materials of the world. The raw value is the index into `SceneData.materials`.
enum Material: Int, CaseIterable {
  case sand, seabed, grass, meadow, pond, soil, paving, path, shell, floor, glass, frame, steel,
    timber
  case solar, lamp, bark, leafDark, leafLight, frond, grassBlade, meadowBlade, blossom, petalGold,
    petalViolet, rock
  case enemyShell, enemyFrame, enemyEye, enemyVent
  case weaponShell, weaponFrame, weaponGlow, glove
  case scorch, spark

  var shaderValue: FMMaterial {
    switch self {
    case .sand: Self.make(0.72, 0.58, 0.38, rough: 0.95, flags: FMMaterialFlagSand)
    case .seabed: Self.make(0.34, 0.3, 0.2, rough: 0.9, flags: FMMaterialFlagSand)
    case .grass: Self.make(0.07, 0.17, 0.035, rough: 0.95)
    case .meadow: Self.make(0.16, 0.24, 0.045, rough: 0.95)
    case .pond: Self.make(0.008, 0.045, 0.045, rough: 0.05, flags: FMMaterialFlagPond)
    case .soil: Self.make(0.09, 0.055, 0.03, rough: 0.95)
    case .paving: Self.make(0.36, 0.34, 0.31, rough: 0.7)
    case .path: Self.make(0.55, 0.48, 0.37, rough: 0.85)
    case .shell: Self.make(0.78, 0.79, 0.8, rough: 0.3, metal: 0.1)
    case .floor: Self.make(0.42, 0.41, 0.4, rough: 0.12)
    case .glass:
      Self.make(0.28, 0.5, 0.55, alpha: 0.24, rough: 0.03, metal: 0.1, flags: FMMaterialFlagGlass)
    case .frame: Self.make(0.045, 0.05, 0.058, rough: 0.4, metal: 0.8)
    case .steel: Self.make(0.52, 0.54, 0.57, rough: 0.25, metal: 1)
    case .timber: Self.make(0.36, 0.17, 0.065, rough: 0.55)
    case .solar: Self.make(0.012, 0.025, 0.07, rough: 0.12, metal: 0.7)
    case .lamp: Self.make(0.8, 0.85, 0.9, rough: 0.4, glow: SIMD3(2.2, 3.2, 4))
    case .bark: Self.make(0.17, 0.11, 0.065, rough: 0.95)
    case .leafDark: Self.make(0.025, 0.11, 0.035, rough: 0.7, flags: FMMaterialFlagFoliage)
    case .leafLight: Self.make(0.13, 0.27, 0.045, rough: 0.65, flags: FMMaterialFlagFoliage)
    case .frond: Self.make(0.08, 0.24, 0.05, rough: 0.55, flags: FMMaterialFlagFoliage)
    case .grassBlade: Self.make(0.26, 0.33, 0.09, rough: 0.8, flags: FMMaterialFlagFoliage)
    case .meadowBlade:
      Self.make(0.46, 0.4, 0.12, rough: 0.8, flags: FMMaterialFlagFoliage)
    case .petalGold: Self.make(0.85, 0.55, 0.05, rough: 0.6, flags: FMMaterialFlagFoliage)
    case .petalViolet: Self.make(0.3, 0.16, 0.6, rough: 0.6, flags: FMMaterialFlagFoliage)
    case .blossom: Self.make(0.75, 0.22, 0.3, rough: 0.6, flags: FMMaterialFlagFoliage)
    case .rock: Self.make(0.19, 0.175, 0.16, rough: 0.85)
    case .enemyShell: Self.make(0.62, 0.36, 0.05, rough: 0.38, metal: 0.45)
    case .enemyFrame: Self.make(0.055, 0.055, 0.065, rough: 0.33, metal: 0.9)
    case .enemyEye: Self.make(0.6, 0.02, 0.01, rough: 0.2, glow: SIMD3(9, 0.35, 0.15))
    case .enemyVent: Self.make(0.7, 0.2, 0.02, rough: 0.4, glow: SIMD3(3, 0.8, 0.08))
    case .weaponShell: Self.make(0.66, 0.68, 0.7, rough: 0.32, metal: 0.35)
    case .weaponFrame: Self.make(0.035, 0.04, 0.048, rough: 0.38, metal: 0.75)
    case .weaponGlow: Self.make(0.05, 0.55, 0.65, rough: 0.2, glow: SIMD3(0.15, 2.4, 3))
    case .glove: Self.make(0.025, 0.028, 0.032, rough: 0.75)
    case .scorch: Self.make(0.012, 0.01, 0.009, rough: 0.9)
    case .spark: Self.make(1, 0.6, 0.15, rough: 0.5, glow: SIMD3(8, 3.6, 0.7))
    }
  }

  private static func make(
    _ r: Float, _ g: Float, _ b: Float, alpha: Float = 1, rough: Float, metal: Float = 0,
    glow: SIMD3<Float> = .zero, flags: Int = 0
  ) -> FMMaterial {
    FMMaterial(
      baseColor: SIMD4(r, g, b, alpha), emissive: glow, roughness: rough, metallic: metal,
      flags: UInt32(flags))
  }
}
