import FMCore
import FMShaderTypes
import simd

/// Gathers the static world: merged geometry per material, repeated meshes, colliders and
/// lights.
struct SceneBuilder {
  /// Side of the squares merged geometry is cut into, so that the renderer can skip what is
  /// out of view.
  private static let chunkSize: Float = 40
  private var merged = [MeshBuilder](repeating: MeshBuilder(), count: Material.allCases.count)
  private var shared: [MeshData] = []
  private var placed: [MeshInstance] = []
  var colliders: [Collider] = []
  var slabs: [Slab] = []
  var lights: [FMPointLight] = []

  /// The merged geometry of one material.
  subscript(material: Material) -> MeshBuilder {
    get { merged[material.rawValue] }
    _modify { yield &merged[material.rawValue] }
  }

  /// Registers a mesh to be placed any number of times.
  mutating func register(_ builder: MeshBuilder) -> Int {
    shared.append(builder.mesh)
    return shared.count - 1
  }

  mutating func place(
    _ mesh: Int, _ material: Material, at position: SIMD3<Float>, yaw: Float,
    scale: Float = 1
  ) {
    let transform =
      simd_float4x4(translation: position) * simd_float4x4(yaw: yaw)
      * simd_float4x4(scale: SIMD3(repeating: scale))
    placed.append(MeshInstance(mesh: mesh, material: material.rawValue, transform: transform))
  }

  /// A yawed box that is drawn and, when `surface` is given, collides with exactly that volume.
  mutating func block(
    _ material: Material, center: SIMD3<Float>, half: SIMD3<Float>, yaw: Float = 0,
    bevel: Float = 0, surface: Surface?
  ) {
    self[material].box(center: center, half: half, bevel: bevel, rotation: .yaw(yaw))
    if let surface {
      colliders.append(
        Collider(shape: .box(center: center, halfExtents: half, yaw: yaw), surface: surface))
    }
  }

  /// An upright cylinder that is drawn and collides.
  mutating func pillar(
    _ material: Material, base: SIMD3<Float>, radius: Float, height: Float, surface: Surface,
    sides: Int = 12
  ) {
    self[material].tube(
      from: base, to: base + SIMD3(0, height, 0), radius: radius, sides: sides)
    colliders.append(
      Collider(shape: .cylinder(base: base, radius: radius, height: height), surface: surface))
  }

  mutating func light(
    _ position: SIMD3<Float>, _ color: SIMD3<Float>, radius: Float,
    intensity: Float
  ) {
    lights.append(
      FMPointLight(position: position, color: color, radius: radius, intensity: intensity))
  }

  /// Meshes and instances for `SceneData`: merged geometry first, by material and square of
  /// ground, then the repeated meshes.
  func assemble() -> (meshes: [MeshData], instances: [MeshInstance]) {
    var meshes: [MeshData] = []
    var instances: [MeshInstance] = []
    for material in Material.allCases where !self[material].isEmpty {
      for chunk in self[material].split(into: Self.chunkSize) {
        instances.append(MeshInstance(mesh: meshes.count, material: material.rawValue))
        meshes.append(chunk)
      }
    }
    let offset = meshes.count
    meshes += shared
    instances += placed.map {
      MeshInstance(mesh: $0.mesh + offset, material: $0.material, transform: $0.transform)
    }
    return (meshes, instances)
  }
}
