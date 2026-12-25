#if !targetEnvironment(simulator)
  import FMCore
  import FMShaderTypes
  import Metal
  import simd

  /// Where one mesh lives in the shared vertex and index buffers.
  struct MeshRange {
    var baseVertex: Int
    var firstIndex: Int
    var indexCount: Int
  }

  /// One draw: an entry of an instance buffer and the mesh it places.
  struct DrawItem {
    var mesh: Int
    /// Index into the instance buffer, passed to shaders as `instance_id`.
    var instance: Int
    var flags: UInt32
    /// World position of the instance's origin, for sorting.
    var position: SIMD3<Float>

    var isGlass: Bool { flags & UInt32(FMMaterialFlagGlass) != 0 }
    var isTwoSided: Bool { flags & UInt32(FMMaterialFlagFoliage) != 0 }
  }

  /// The level's data on the GPU. Never changes after creation.
  struct SceneBuffers {
    let vertices: any MTLBuffer
    let indices: any MTLBuffer
    let materials: any MTLBuffer
    let pointLights: any MTLBuffer
    let water: any MTLBuffer
    let terrain: any MTLBuffer
    let heights: any MTLBuffer
    let staticInstances: any MTLBuffer
    let ranges: [MeshRange]
    let staticItems: [DrawItem]
    let pointLightCount: Int

    init(world: WorldData, device: any MTLDevice, residency: Residency) throws {
      let scene = world.scene
      let allInstances = scene.staticInstances + scene.models.values.flatMap(\.self)
      for instance in allInstances {
        guard scene.meshes.indices.contains(instance.mesh) else {
          throw RendererError.invalidScene("mesh \(instance.mesh)")
        }
        guard scene.materials.indices.contains(instance.material) else {
          throw RendererError.invalidScene("material \(instance.material)")
        }
      }

      var allVertices: [FMVertex] = []
      var allIndices: [UInt32] = []
      var ranges: [MeshRange] = []
      for mesh in scene.meshes {
        guard mesh.indices.allSatisfy({ $0 < mesh.vertices.count }) else {
          throw RendererError.invalidScene("vertex index out of range")
        }
        ranges.append(
          MeshRange(
            baseVertex: allVertices.count, firstIndex: allIndices.count,
            indexCount: mesh.indices.count))
        allVertices += mesh.vertices
        allIndices += mesh.indices
      }
      self.ranges = ranges

      var uniforms: [FMInstanceUniforms] = []
      var items: [DrawItem] = []
      for (index, instance) in scene.staticInstances.enumerated() {
        uniforms.append(
          FMInstanceUniforms(
            model: instance.transform, previousModel: instance.transform,
            material: instance.material, highlight: 0))
        items.append(
          DrawItem(
            mesh: instance.mesh, instance: index,
            flags: scene.materials[instance.material].flags,
            position: instance.transform.translation))
      }
      staticItems = items

      let lights = Array(scene.pointLights.prefix(Int(FM_MAX_POINT_LIGHTS)))
      pointLightCount = lights.count

      let field = world.level.terrain
      var terrainParameters = FMTerrainParameters()
      terrainParameters.origin = field.origin
      terrainParameters.cellSize = field.cellSize
      terrainParameters.columns = UInt32(field.columns)
      terrainParameters.rows = UInt32(field.rows)

      vertices = try residency.makeBuffer(device: device, values: allVertices, label: "vertices")
      indices = try residency.makeBuffer(device: device, values: allIndices, label: "indices")
      materials = try residency.makeBuffer(
        device: device, values: scene.materials, label: "materials")
      pointLights = try residency.makeBuffer(device: device, values: lights, label: "lights")
      water = try residency.makeBuffer(device: device, values: [scene.water], label: "water")
      terrain = try residency.makeBuffer(
        device: device, values: [terrainParameters], label: "terrain")
      heights = try residency.makeBuffer(device: device, values: field.heights, label: "heights")
      staticInstances = try residency.makeBuffer(
        device: device, values: uniforms, label: "static instances")
    }
  }
#endif
