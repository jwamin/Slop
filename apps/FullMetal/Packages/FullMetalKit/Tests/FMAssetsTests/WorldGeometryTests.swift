import FMCore
import FMShaderTypes
import Testing
import simd

@testable import FMAssets

private let world = WorldGenerator.makeWorld()

struct WorldGeometryTests {
  @Test func indicesAreInRange() {
    for mesh in world.scene.meshes {
      #expect(!mesh.indices.isEmpty)
      #expect(mesh.indices.count.isMultiple(of: 3))
      #expect(mesh.indices.allSatisfy { $0 < mesh.vertices.count })
    }
    let instances = world.scene.staticInstances + world.scene.models.values.flatMap { $0 }
    for instance in instances {
      #expect(world.scene.meshes.indices.contains(instance.mesh))
      #expect(world.scene.materials.indices.contains(instance.material))
    }
  }

  @Test func normalsAreUnitLength() {
    for mesh in world.scene.meshes {
      #expect(mesh.vertices.allSatisfy { abs(simd_length($0.normal) - 1) < 1e-4 })
    }
  }

  @Test func trianglesAreNotDegenerateAndWindWithTheirNormals() {
    var degenerate = 0
    var reversed = 0
    for mesh in world.scene.meshes {
      for start in stride(from: 0, to: mesh.indices.count, by: 3) {
        let v = (0..<3).map { mesh.vertices[Int(mesh.indices[start + $0])] }
        let cross = simd_cross(v[1].position - v[0].position, v[2].position - v[0].position)
        if simd_length(cross) <= 1e-7 { degenerate += 1 }
        if simd_dot(cross, v[0].normal + v[1].normal + v[2].normal) <= 0 { reversed += 1 }
      }
    }
    #expect(degenerate == 0)
    #expect(reversed == 0)
  }

  /// Winding agreeing with normals would also pass for an inside-out solid; the signed volume
  /// of a closed one tells them apart.
  @Test func solidsFaceOutwards() {
    var generator = SeededGenerator(seed: 3)
    var box = MeshBuilder()
    box.box(center: SIMD3(1, 2, 3), half: SIMD3(1, 0.5, 2), bevel: 0.2)
    var tube = MeshBuilder()
    tube.tube(from: .zero, to: SIMD3(1, 2, 0), radius: 0.5, endRadius: 0.2)
    var ball = MeshBuilder()
    ball.ellipsoid(center: .zero, radii: SIMD3(1, 2, 3))
    var rock = MeshBuilder()
    rock.boulder(radii: SIMD3(1, 1, 1), generator: &generator)
    var ring = MeshBuilder()
    ring.torus(center: .zero, radius: 2, thickness: 0.3)
    for solid in [box, tube, ball, rock, ring] {
      var volume: Float = 0
      for start in stride(from: 0, to: solid.indices.count, by: 3) {
        let p = (0..<3).map { solid.vertices[Int(solid.indices[start + $0])].position }
        volume += simd_dot(p[0], simd_cross(p[1], p[2])) / 6
      }
      #expect(volume > 0)
    }
  }

  @Test func generationIsDeterministic() {
    let other = WorldGenerator.makeWorld()
    #expect(other.level == world.level)
    #expect(other.level.slabs == world.level.slabs)
    #expect(other.scene.meshes.count == world.scene.meshes.count)
    for (a, b) in zip(other.scene.meshes, world.scene.meshes) {
      #expect(a.indices == b.indices)
      #expect(
        a.vertices.elementsEqual(b.vertices) {
          $0.position == $1.position && $0.normal == $1.normal && $0.uv == $1.uv
        })
    }
    #expect(
      other.scene.staticInstances.map(\.transform) == world.scene.staticInstances.map(\.transform))
  }

  @Test func seedChangesTheCoastButNotTheSpawns() {
    let other = WorldGenerator.makeWorld(seed: 99)
    #expect(other.level.terrain != world.level.terrain)
    #expect(other.level.playerSpawn.position.x == world.level.playerSpawn.position.x)
  }

  @Test func modelsMatchTheirContracts() throws {
    func positions(_ kind: ModelKind) throws -> [SIMD3<Float>] {
      try #require(world.scene.models[kind]).flatMap { part in
        world.scene.meshes[part.mesh].vertices.map {
          let p = part.transform * SIMD4($0.position, 1)
          return SIMD3(p.x, p.y, p.z)
        }
      }
    }
    let enemy = try positions(.enemy)
    #expect(enemy.allSatisfy { simd_length(SIMD2($0.x, $0.z)) <= ActorMetrics.enemyRadius })
    #expect(enemy.allSatisfy { $0.y >= -0.001 && $0.y <= ActorMetrics.enemyHeight + 0.01 })
    #expect(enemy.map(\.y).max()! > ActorMetrics.enemyHeight - 0.1)
    // The weapon stays in front of the near plane, below the crosshair and to the right.
    let weapon = try positions(.weapon)
    #expect(weapon.allSatisfy { $0.z < -0.08 && $0.y < -0.05 })
    #expect(weapon.map(\.x).reduce(0, +) / Float(weapon.count) > 0.1)
    let impact = try positions(.impact)
    #expect(impact.allSatisfy { simd_length($0) < 0.35 && $0.y >= -0.001 })
    // A fragment is small and turns about its own middle.
    let debris = try positions(.debris)
    #expect(debris.allSatisfy { simd_length($0) < 0.15 })
    #expect(simd_length(debris.reduce(.zero, +) / Float(debris.count)) < 0.05)
  }

  /// Chunking the merged geometry must neither lose nor invent triangles.
  @Test func splittingKeepsEveryTriangle() {
    var builder = MeshBuilder()
    for x in stride(from: Float(-90), through: 90, by: 30) {
      builder.box(center: SIMD3(x, 0, x / 2), half: SIMD3(1, 1, 1))
    }
    let parts = builder.split(into: 40)
    #expect(parts.count > 1)
    func corners(_ mesh: MeshData) -> [Float] {
      mesh.indices.map { mesh.vertices[Int($0)].position.sum() }
    }
    #expect(parts.flatMap(corners).sorted() == corners(builder.mesh).sorted())
  }

  @Test func lightsFitTheShaderLimit() {
    #expect(world.scene.pointLights.count <= Int(FM_MAX_POINT_LIGHTS))
  }

  @Test func sunIsAboveTheHorizonAndUnit() {
    #expect(world.scene.sky.sunDirection.y > 0)
    #expect(abs(simd_length(world.scene.sky.sunDirection) - 1) < 1e-5)
  }
}
