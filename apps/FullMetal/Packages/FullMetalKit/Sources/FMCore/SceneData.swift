import FMShaderTypes
import simd

/// An indexed triangle list, counter-clockwise seen from outside.
public struct MeshData: Sendable {
  public var vertices: [FMVertex]
  public var indices: [UInt32]

  /// Creates a mesh.
  public init(vertices: [FMVertex], indices: [UInt32]) {
    self.vertices = vertices
    self.indices = indices
  }
}

/// One placement of a mesh with a material.
public struct MeshInstance: Sendable {
  /// Index into `SceneData.meshes`.
  public var mesh: Int
  /// Index into `SceneData.materials`.
  public var material: Int
  /// World transform for static instances; model-space transform for model parts.
  public var transform: simd_float4x4

  /// Creates an instance.
  public init(mesh: Int, material: Int, transform: simd_float4x4 = matrix_identity_float4x4) {
    self.mesh = mesh
    self.material = material
    self.transform = transform
  }
}

/// A moving thing the renderer draws from the snapshot.
public enum ModelKind: Sendable, Hashable, CaseIterable {
  /// Origin at the feet, facing -z, sized by `ActorMetrics`.
  case enemy
  /// In view space: origin at the eye, barrel towards -z, placed to the lower right.
  /// The renderer uses `model = inverse(view) * part` and
  /// `previousModel = inverse(previousView) * previousPart`, so it keeps still on screen.
  case weapon
  /// Centred on the hit point, +y along the surface normal.
  case impact
  /// One fragment of a destroyed enemy, centred on its own origin. The renderer places,
  /// scales and spins copies of it. A scene may have none; then none are drawn.
  case debris
}

/// Everything static that the renderer needs.
public struct SceneData: Sendable {
  public var meshes: [MeshData]
  public var materials: [FMMaterial]
  /// The level, including the terrain mesh. The water surface is the renderer's own.
  public var staticInstances: [MeshInstance]
  /// Parts of each moving model, relative to the model's origin.
  public var models: [ModelKind: [MeshInstance]]
  public var pointLights: [FMPointLight]
  public var sky: FMSkyParameters
  public var water: FMWaterParameters

  /// Creates scene data.
  public init(
    meshes: [MeshData] = [], materials: [FMMaterial] = [], staticInstances: [MeshInstance] = [],
    models: [ModelKind: [MeshInstance]] = [:], pointLights: [FMPointLight] = [],
    sky: FMSkyParameters, water: FMWaterParameters
  ) {
    self.meshes = meshes
    self.materials = materials
    self.staticInstances = staticInstances
    self.models = models
    self.pointLights = pointLights
    self.sky = sky
    self.water = water
  }
}

/// One generated world. FMAssets produces it.
public struct WorldData: Sendable {
  public var level: LevelData
  public var scene: SceneData

  /// Creates a world.
  public init(level: LevelData, scene: SceneData) {
    self.level = level
    self.scene = scene
  }
}
