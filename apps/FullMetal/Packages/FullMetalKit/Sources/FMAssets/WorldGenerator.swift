import FMCore
import FMShaderTypes
import simd

/// Builds the island slice: beach, one wedge of the ring building and part of its courtyard,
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
    RingBuilding.build(&scene)
    let plants = Vegetation(scene: &scene, generator: &generator)
    Outdoors.build(
      &scene, terrain: terrain, plants: plants, generator: &generator, seed: seed)

    var (meshes, instances) = scene.assemble()
    var models: [ModelKind: [MeshInstance]] = [:]
    let parts: [(ModelKind, [Material: MeshBuilder])] = [
      (.enemy, Models.enemy()), (.weapon, Models.weapon()), (.impact, Models.impact()),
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

    let surfPoints = stride(from: Float(-60), through: 60, by: 12).map { x in
      SIMD3(x, Layout.waterLevel, Terrain.shoreZ(x: x, seed: seed))
    }
    let level = LevelData(
      terrain: terrain.heightfield, waterLevel: Layout.waterLevel, colliders: scene.colliders,
      playerSpawn: spawn(terrain, x: 0, z: -43, yaw: .pi),
      enemySpawns: [
        // Atrium, wings, the beach flanks and the courtyard.
        spawn(terrain, x: 0, z: -13, yaw: 0),
        spawn(terrain, x: -24, z: -8, yaw: -0.3),
        spawn(terrain, x: 24, z: -8, yaw: 0.3),
        spawn(terrain, x: -30, z: -30, yaw: -1.9),
        spawn(terrain, x: 30, z: -30, yaw: 1.9),
        spawn(terrain, x: -6, z: 8, yaw: 0),
        spawn(terrain, x: 6, z: 8, yaw: 0),
      ],
      surfPoints: surfPoints)
    return WorldData(
      level: level,
      scene: SceneData(
        meshes: meshes, materials: Material.allCases.map(\.shaderValue),
        staticInstances: instances, models: models, pointLights: scene.lights, sky: sky,
        water: .gentleSurf))
  }

  private static func spawn(_ terrain: Terrain, x: Float, z: Float, yaw: Float) -> SpawnPoint {
    SpawnPoint(position: SIMD3(x, terrain.heightfield.height(x: x, z: z), z), yaw: yaw)
  }
}
