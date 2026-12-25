import FMCore
import FMShaderTypes
import simd

/// A hand-written scene: a floor, a red box hiding a larger blue one, a lamp post, a glass
/// pane, foliage, and enemy, weapon and impact models made of boxes.
enum TestScene {
  static let eye = SIMD3<Float>(0, ActorMetrics.playerEyeHeight, 0)

  private enum Mesh {
    static let box = 0
    static let floor = 1
    static let card = 2
  }

  private enum Material {
    static let stone = 0
    static let red = 1
    static let blue = 2
    static let metal = 3
    static let lamp = 4
    static let glass = 5
    static let foliage = 6
  }

  static func makeWorld() -> WorldData {
    let materials = [
      material(SIMD4(0.55, 0.5, 0.42, 1), roughness: 0.9),
      material(SIMD4(0.7, 0.04, 0.03, 1), roughness: 0.6),
      material(SIMD4(0.03, 0.08, 0.7, 1), roughness: 0.6),
      material(SIMD4(0.45, 0.47, 0.5, 1), roughness: 0.35, metallic: 1),
      material(SIMD4(0.1, 0.1, 0.1, 1), roughness: 1, emissive: SIMD3(6, 4, 1.5)),
      material(
        SIMD4(0.4, 0.75, 0.8, 0.3), roughness: 0.05, flags: UInt32(FMMaterialFlagGlass)),
      material(SIMD4(0.08, 0.35, 0.05, 1), roughness: 0.8, flags: UInt32(FMMaterialFlagFoliage)),
    ]
    let staticInstances = [
      MeshInstance(mesh: Mesh.floor, material: Material.stone),
      // Nearer first, so that only the depth test keeps the blue box behind it.
      box(Material.red, at: SIMD3(0, 1.6, -4), size: SIMD3(1, 1, 1)),
      box(Material.blue, at: SIMD3(0, 1.6, -8), size: SIMD3(4, 2.6, 1)),
      box(Material.metal, at: SIMD3(-4, 1.5, -7), size: SIMD3(0.5, 3, 0.5)),
      box(Material.lamp, at: SIMD3(-4, 3.2, -7), size: SIMD3(0.4, 0.4, 0.4)),
      box(Material.glass, at: SIMD3(-2.2, 1.2, -4.5), size: SIMD3(1.4, 2.4, 0.08)),
      MeshInstance(
        mesh: Mesh.card, material: Material.foliage,
        transform: simd_float4x4(translation: SIMD3(3.2, 0, -5))
          * simd_float4x4(yaw: 2.6) * simd_float4x4(scale: SIMD3(1.2, 1.8, 1))),
    ]
    let models: [ModelKind: [MeshInstance]] = [
      .enemy: [
        box(Material.metal, at: SIMD3(0, 0.9, 0), size: SIMD3(0.8, 1.3, 0.6)),
        box(Material.lamp, at: SIMD3(0, 1.65, -0.1), size: SIMD3(0.3, 0.3, 0.3)),
      ],
      .weapon: [
        box(Material.metal, at: SIMD3(0.22, -0.2, -0.55), size: SIMD3(0.09, 0.12, 0.45))
      ],
      .impact: [box(Material.lamp, at: .zero, size: SIMD3(0.1, 0.03, 0.1))],
    ]
    let terrain = Heightfield(
      origin: SIMD2(-30, -30), cellSize: 60, columns: 2, rows: 2, heights: [0, 0, 0, 0])
    let level = LevelData(
      terrain: terrain, waterLevel: -1, playerSpawn: SpawnPoint(position: .zero))
    let scene = SceneData(
      meshes: [makeBox(), makeFloor(halfExtent: 30), makeCard()],
      materials: materials,
      staticInstances: staticInstances,
      models: models,
      pointLights: [
        FMPointLight(
          position: SIMD3(-3.6, 3.2, -6.4), color: SIMD3(1, 0.6, 0.25), radius: 9, intensity: 25)
      ],
      sky: .clearDay,
      water: .gentleSurf)
    return WorldData(level: level, scene: scene)
  }

  static func makeSnapshot(enemyX: Float = 1.8, epoch: UInt32 = 1) -> WorldSnapshot {
    WorldSnapshot(
      epoch: epoch,
      enemies: [EnemyState(id: 1, position: SIMD3(enemyX, 0, -5.5), yaw: .pi)],
      impacts: [
        ImpactState(id: 2, position: SIMD3(0.3, 1.8, -3.5), normal: SIMD3(0, 0, 1), surface: .stone)
      ])
  }

  static func makeFrame(
    yaw: Float = 0, pitch: Float = 0, position: SIMD3<Float> = eye,
    snapshot: WorldSnapshot = makeSnapshot(), time: Double = 0,
    settings: RenderSettings = RenderSettings(upscaling: .native)
  ) -> RenderFrame {
    RenderFrame(
      snapshot: snapshot, camera: CameraPose(position: position, yaw: yaw, pitch: pitch),
      time: time, settings: settings)
  }

  private static func material(
    _ color: SIMD4<Float>, roughness: Float, metallic: Float = 0, emissive: SIMD3<Float> = .zero,
    flags: UInt32 = 0
  ) -> FMMaterial {
    FMMaterial(
      baseColor: color, emissive: emissive, roughness: roughness, metallic: metallic, flags: flags)
  }

  private static func box(
    _ material: Int, at center: SIMD3<Float>, size: SIMD3<Float>
  ) -> MeshInstance {
    MeshInstance(
      mesh: Mesh.box, material: material,
      transform: simd_float4x4(translation: center) * simd_float4x4(scale: size))
  }

  /// A quad from `origin` along `u` and `v`, counter-clockwise seen from `u × v`.
  private static func addQuad(
    to mesh: inout MeshData, origin: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>
  ) {
    let base = UInt32(mesh.vertices.count)
    let normal = simd_normalize(simd_cross(u, v))
    for corner in [SIMD2<Float>(0, 0), SIMD2(1, 0), SIMD2(1, 1), SIMD2(0, 1)] {
      mesh.vertices.append(
        FMVertex(
          position: origin + u * corner.x + v * corner.y, normal: normal,
          uv: SIMD2(corner.x, 1 - corner.y)))
    }
    mesh.indices += [0, 1, 2, 0, 2, 3].map { base + $0 }
  }

  /// A unit cube centred on the origin.
  private static func makeBox() -> MeshData {
    var mesh = MeshData(vertices: [], indices: [])
    let x = SIMD3<Float>(1, 0, 0)
    let y = SIMD3<Float>(0, 1, 0)
    let z = SIMD3<Float>(0, 0, 1)
    let low = SIMD3<Float>(repeating: -0.5)
    let high = SIMD3<Float>(repeating: 0.5)
    addQuad(to: &mesh, origin: SIMD3(-0.5, -0.5, 0.5), u: x, v: y)
    addQuad(to: &mesh, origin: SIMD3(0.5, -0.5, -0.5), u: -x, v: y)
    addQuad(to: &mesh, origin: SIMD3(0.5, -0.5, 0.5), u: -z, v: y)
    addQuad(to: &mesh, origin: low, u: z, v: y)
    addQuad(to: &mesh, origin: SIMD3(-0.5, 0.5, 0.5), u: x, v: -z)
    addQuad(to: &mesh, origin: SIMD3(high.x, low.y, low.z), u: -x, v: z)
    return mesh
  }

  private static func makeFloor(halfExtent: Float) -> MeshData {
    var mesh = MeshData(vertices: [], indices: [])
    addQuad(
      to: &mesh, origin: SIMD3(-halfExtent, 0, halfExtent), u: SIMD3(2 * halfExtent, 0, 0),
      v: SIMD3(0, 0, -2 * halfExtent))
    return mesh
  }

  private static func makeCard() -> MeshData {
    var mesh = MeshData(vertices: [], indices: [])
    addQuad(to: &mesh, origin: SIMD3(-0.5, 0, 0), u: SIMD3(1, 0, 0), v: SIMD3(0, 1, 0))
    return mesh
  }
}
