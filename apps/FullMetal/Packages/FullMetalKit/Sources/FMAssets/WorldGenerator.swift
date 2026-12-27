import FMCore
import FMShaderTypes
import simd

/// Builds the island: beach all round, the closed ring building and the garden inside it,
/// with the collision that matches it and the moving models.
public enum WorldGenerator {
  /// The seed the game uses.
  public static let defaultSeed: UInt64 = 0x15_1A4D

  /// Generates the world. The same seed always gives the same world.
  ///
  /// The seed varies the coastline, dunes and planting; the building and spawn points stay put.
  public static func makeWorld(seed: UInt64 = defaultSeed) -> WorldData {
    var generator = SeededGenerator(seed: seed)
    var scene = SceneBuilder()
    let terrain = Terrain(seed: seed)
    terrain.addMeshes(to: &scene)
    let plants = Vegetation(scene: &scene, generator: &generator)
    RingBuilding.build(&scene, plants: plants)
    Outdoors.build(
      &scene, terrain: terrain, plants: plants, generator: &generator, seed: seed)
    Garden.build(&scene, plants: plants, generator: &generator)

    var (meshes, instances) = scene.assemble()
    var models: [ModelKind: [MeshInstance]] = [:]
    let parts: [(ModelKind, [Material: MeshBuilder])] = [
      (.enemy, Models.enemy()), (.weapon, Models.weapon()), (.impact, Models.impact()),
      (.debris, Models.debris()),
    ]
    for (kind, builders) in parts {
      models[kind] = Material.allCases.compactMap { material in
        guard let builder = builders[material] else { return nil }
        meshes.append(builder.mesh)
        return MeshInstance(mesh: meshes.count - 1, material: material.rawValue)
      }
    }

    var sky = FMSkyParameters.clearDay
    // Afternoon sun from the sea side, so the facade facing the player is lit.
    sky.sunDirection = simd_normalize(SIMD3(-0.5, 0.62, -0.42))

    // Every 12 m or so round the whole coast.
    let surfCount = Int(2 * Float.pi * Layout.coastRadius / 12)
    let surfPoints = (0..<surfCount).map { i in
      let angle = Float(i) / Float(surfCount) * 2 * .pi
      return Layout.ring(angle, Terrain.shoreRadius(angle, seed: seed), Layout.waterLevel)
    }
    var water = FMWaterParameters.gentleSurf
    water.center = Layout.ringCenter
    water.radial = 1
    let level = LevelData(
      terrain: terrain.heightfield, waterLevel: Layout.waterLevel, colliders: scene.colliders,
      slabs: scene.slabs,
      playerSpawn: spawn(terrain, x: 0, z: -43, yaw: .pi),
      enemySpawns: Layout.enemySpawns.map { spawn(terrain, x: $0.x, z: $0.y, yaw: 0) }
        + Layout.upperSpawns.map { level, p in
          SpawnPoint(position: SIMD3(p.x, Layout.levelHeight(level), p.y))
        },
      surfPoints: surfPoints)
    return WorldData(
      level: level,
      scene: SceneData(
        meshes: meshes, materials: Material.allCases.map(\.shaderValue),
        staticInstances: instances, models: models, pointLights: scene.lights, sky: sky,
        water: water))
  }

  private static func spawn(_ terrain: Terrain, x: Float, z: Float, yaw: Float) -> SpawnPoint {
    SpawnPoint(position: SIMD3(x, terrain.heightfield.height(x: x, z: z), z), yaw: yaw)
  }
}
