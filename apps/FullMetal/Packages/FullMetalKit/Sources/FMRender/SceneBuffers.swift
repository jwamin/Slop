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
    /// A sphere round the placed mesh, centre and radius. Infinite for moving things.
    var bounds = SIMD4<Float>(0, 0, 0, .infinity)

    var isGlass: Bool { flags & UInt32(FMMaterialFlagGlass) != 0 }
    var isTwoSided: Bool { flags & UInt32(FMMaterialFlagFoliage) != 0 }
  }

  /// The level's data on the GPU. Never changes after creation.
  struct SceneBuffers {
    let vertices: any MTLBuffer
    let indices: any MTLBuffer
    let materials: any MTLBuffer
    let water: any MTLBuffer
    let terrain: any MTLBuffer
    let heights: any MTLBuffer
    let staticInstances: any MTLBuffer
    let ranges: [MeshRange]
    let staticItems: [DrawItem]
    /// All the level's point lights; each frame draws with those in view.
    let lights: [FMPointLight]

    /// A sphere round a mesh's vertices: centre of their box, then the farthest from it.
    private static func boundingSphere(_ mesh: MeshData) -> SIMD4<Float> {
      guard let first = mesh.vertices.first?.position else { return .zero }
      var low = first
      var high = first
      for vertex in mesh.vertices {
        low = simd_min(low, vertex.position)
        high = simd_max(high, vertex.position)
      }
      let center = (low + high) / 2
      let radius = mesh.vertices.reduce(Float(0)) {
        max($0, simd_distance($1.position, center))
      }
      return SIMD4(center, radius)
    }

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

      let spheres = scene.meshes.map(Self.boundingSphere)
      var uniforms: [FMInstanceUniforms] = []
      var items: [DrawItem] = []
      // Placements of one mesh lie together, so that a run of them is one draw.
      let ordered = scene.staticInstances.enumerated()
        .sorted { ($0.element.mesh, $0.offset) < ($1.element.mesh, $1.offset) }.map(\.element)
      for (index, instance) in ordered.enumerated() {
        let transform = instance.transform
        uniforms.append(
          FMInstanceUniforms(
            model: transform, previousModel: transform,
            material: instance.material, highlight: 0))
        let sphere = spheres[instance.mesh]
        let center = transform * SIMD4(sphere.x, sphere.y, sphere.z, 1)
        let scale =
          [transform.columns.0, transform.columns.1, transform.columns.2]
          .map { simd_length($0) }.max() ?? 1
        items.append(
          DrawItem(
            mesh: instance.mesh, instance: index,
            flags: scene.materials[instance.material].flags,
            bounds: SIMD4(center.x, center.y, center.z, sphere.w * scale)))
      }
      staticItems = items
      lights = scene.pointLights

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
      water = try residency.makeBuffer(device: device, values: [scene.water], label: "water")
      terrain = try residency.makeBuffer(
        device: device, values: [terrainParameters], label: "terrain")
      heights = try residency.makeBuffer(device: device, values: field.heights, label: "heights")
      staticInstances = try residency.makeBuffer(
        device: device, values: uniforms, label: "static instances")
    }
  }
#endif
