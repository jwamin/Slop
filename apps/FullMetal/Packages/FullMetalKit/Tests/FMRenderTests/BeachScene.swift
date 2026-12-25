import FMCore
import FMShaderTypes
import simd

/// A straight beach: the sea to the north (-z) of `shoreZ`, sand rising gently to the south.
enum BeachScene {
  static let shoreZ: Float = -8
  static let eye = SIMD3<Float>(0, 3, 0)

  static func makeTerrain() -> Heightfield {
    let samples = 65
    let cell: Float = 1.5
    let origin = SIMD2<Float>(-48, -48)
    var heights: [Float] = []
    for row in 0..<samples {
      for column in 0..<samples {
        let x = origin.x + Float(column) * cell
        let z = origin.y + Float(row) * cell
        // A wandering waterline, a flat foreshore and a steeper drop under water.
        let inland = z - shoreZ - 1.2 * sin(x * 0.21)
        heights.append(inland < 0 ? max(inland * 0.11, -4) : min(0.0125 * inland * inland, 1.6))
      }
    }
    return Heightfield(
      origin: origin, cellSize: cell, columns: samples, rows: samples, heights: heights)
  }

  static func makeWorld() -> WorldData {
    let terrain = makeTerrain()
    let vertices = (0..<(terrain.columns * terrain.rows)).map { index in
      let position = terrain.position(
        column: index % terrain.columns, row: index / terrain.columns)
      return FMVertex(
        position: position, normal: terrain.normal(x: position.x, z: position.z), uv: .zero)
    }
    let sand = FMMaterial(
      baseColor: SIMD4(0.72, 0.58, 0.38, 1), emissive: .zero, roughness: 0.95, metallic: 0,
      flags: UInt32(FMMaterialFlagSand))
    let level = LevelData(
      terrain: terrain, waterLevel: 0, playerSpawn: SpawnPoint(position: .zero))
    let scene = SceneData(
      meshes: [MeshData(vertices: vertices, indices: terrain.triangleIndices())],
      materials: [sand], staticInstances: [MeshInstance(mesh: 0, material: 0)],
      sky: .clearDay, water: .gentleSurf)
    return WorldData(level: level, scene: scene)
  }

  static func makeFrame(
    time: Double, pitch: Float = -0.45, yaw: Float = 0, position: SIMD3<Float> = eye,
    settings: RenderSettings = RenderSettings(upscaling: .native)
  ) -> RenderFrame {
    RenderFrame(
      snapshot: WorldSnapshot(epoch: 1),
      camera: CameraPose(position: position, yaw: yaw, pitch: pitch), time: time,
      settings: settings)
  }
}
