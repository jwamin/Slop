import FMCore
import FMRender
import Metal
import Testing

/// Hosted in the app, so the default library is the app's compiled shaders.
struct AppLinkTests {
  @Test func appShaderLibraryLoads() throws {
    let device = try #require(MTLCreateSystemDefaultDevice())
    let library = try #require(device.makeDefaultLibrary())
    let level = LevelData(
      terrain: Heightfield(
        origin: .zero, cellSize: 1, columns: 2, rows: 2, heights: [0, 0, 0, 0]),
      waterLevel: -1, playerSpawn: SpawnPoint(position: .zero))
    let world = WorldData(level: level, scene: SceneData(sky: .clearDay, water: .gentleSurf))
    let resources = RendererResources(device: device, library: library, world: world)
    #expect(resources.world.level.waterLevel == -1)
  }
}
