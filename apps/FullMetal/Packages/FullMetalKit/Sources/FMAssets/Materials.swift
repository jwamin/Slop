import FMCore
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

  /// Every colour is a mixture of inks; a glow is one too, times its brightness.
  var shaderValue: FMMaterial {
    switch self {
    case .sand:
      Self.make(
        InkColor(c: 2, m: 18, y: 43, k: 11), rough: 0.95, flags: FMMaterialFlagSand)
    case .seabed:
      Self.make(
        InkColor(c: 28, m: 30, y: 51, k: 10), rough: 0.9, flags: FMMaterialFlagSand)
    case .grass: Self.make(InkColor(c: 64, m: 0, y: 100, k: 38), rough: 0.95)
    case .meadow: Self.make(InkColor(c: 42, m: 0, y: 100, k: 32), rough: 0.95)
    case .pond:
      Self.make(
        InkColor(c: 100, m: 52, y: 61, k: 40), rough: 0.05, flags: FMMaterialFlagPond)
    case .soil: Self.make(InkColor(c: 64, m: 76, y: 100, k: 23), rough: 0.95)
    case .paving: Self.make(InkColor(c: 31, m: 28, y: 30, k: 6), rough: 0.7)
    case .path: Self.make(InkColor(c: 12, m: 18, y: 34, k: 5), rough: 0.85)
    case .shell: Self.make(InkColor(c: 8, m: 6, y: 3, k: 1), rough: 0.3, metal: 0.1)
    case .floor: Self.make(InkColor(c: 28, m: 24, y: 23, k: 2), rough: 0.12)
    case .glass:
      Self.make(
        InkColor(c: 50, m: 2, y: 9, k: 4), alpha: 0.24, rough: 0.03, metal: 0.1,
        flags: FMMaterialFlagGlass)
    case .frame: Self.make(InkColor(c: 88, m: 82, y: 72, k: 10), rough: 0.4, metal: 0.8)
    case .steel: Self.make(InkColor(c: 22, m: 16, y: 10, k: 1), rough: 0.25, metal: 1)
    case .timber: Self.make(InkColor(c: 22, m: 64, y: 100, k: 3), rough: 0.55)
    case .solar: Self.make(InkColor(c: 100, m: 85, y: 5, k: 33), rough: 0.12, metal: 0.7)
    case .lamp:
      Self.make(
        InkColor(c: 8, m: 3, y: 0, k: 0), rough: 0.4,
        glow: InkColor(c: 21, m: 0, y: 0, k: 0).linear * 4.1)
    case .bark: Self.make(InkColor(c: 49, m: 60, y: 80, k: 16), rough: 0.95)
    case .leafDark:
      Self.make(
        InkColor(c: 80, m: 0, y: 100, k: 48), rough: 0.7, flags: FMMaterialFlagFoliage)
    case .leafLight:
      Self.make(
        InkColor(c: 58, m: 0, y: 100, k: 20), rough: 0.65, flags: FMMaterialFlagFoliage)
    case .frond:
      Self.make(
        InkColor(c: 72, m: 0, y: 100, k: 20), rough: 0.55, flags: FMMaterialFlagFoliage)
    case .grassBlade:
      Self.make(
        InkColor(c: 46, m: 12, y: 100, k: 4), rough: 0.8, flags: FMMaterialFlagFoliage)
    case .meadowBlade:
      Self.make(
        InkColor(c: 18, m: 20, y: 60, k: 5), rough: 0.8, flags: FMMaterialFlagFoliage)
    case .petalGold:
      Self.make(
        InkColor(c: 0, m: 18, y: 100, k: 0), rough: 0.6, flags: FMMaterialFlagFoliage)
    case .petalViolet:
      Self.make(
        InkColor(c: 62, m: 84, y: 0, k: 0), rough: 0.6, flags: FMMaterialFlagFoliage)
    case .blossom:
      Self.make(
        InkColor(c: 0, m: 80, y: 12, k: 0), rough: 0.6, flags: FMMaterialFlagFoliage)
    case .rock: Self.make(InkColor(c: 56, m: 50, y: 51, k: 2), rough: 0.85)
    case .enemyShell: Self.make(InkColor(c: 0, m: 26, y: 100, k: 10), rough: 0.38, metal: 0.45)
    case .enemyFrame: Self.make(InkColor(c: 86, m: 83, y: 73, k: 4), rough: 0.33, metal: 0.9)
    case .enemyEye:
      Self.make(
        InkColor(c: 0, m: 100, y: 100, k: 2), rough: 0.2,
        glow: InkColor(c: 0, m: 90, y: 100, k: 0).linear * 2.5)
    case .enemyVent:
      Self.make(
        InkColor(c: 0, m: 66, y: 100, k: 0), rough: 0.4,
        glow: InkColor(c: 0, m: 50, y: 100, k: 0).linear * 3.3)
    case .weaponShell: Self.make(InkColor(c: 34, m: 24, y: 16, k: 8), rough: 0.32, metal: 0.35)
    case .weaponFrame: Self.make(InkColor(c: 95, m: 90, y: 80, k: 4), rough: 0.38, metal: 0.75)
    case .weaponGlow:
      Self.make(
        InkColor(c: 100, m: 20, y: 10, k: 10), rough: 0.2,
        glow: InkColor(c: 85, m: 10, y: 0, k: 0).linear * 1.4)
    case .glove: Self.make(InkColor(c: 100, m: 99, y: 93, k: 5), rough: 0.75)
    case .scorch: Self.make(InkColor(c: 93, m: 95, y: 100, k: 43), rough: 0.9)
    case .spark:
      Self.make(
        InkColor(c: 0, m: 18, y: 80, k: 0), rough: 0.5,
        glow: InkColor(c: 0, m: 32, y: 95, k: 0).linear * 8.4)
    }
  }

  private static func make(
    _ ink: InkColor, alpha: Float = 1, rough: Float, metal: Float = 0,
    glow: SIMD3<Float> = .zero, flags: Int = 0
  ) -> FMMaterial {
    FMMaterial(
      baseColor: SIMD4(ink.linear, alpha), emissive: glow, roughness: rough, metallic: metal,
      flags: UInt32(flags))
  }
}
