/// What a surface is made of, for impact effects and sounds.
public enum Surface: Sendable, Equatable, CaseIterable {
  case sand
  case stone
  case metal
  case glass
  case foliage
}

/// A solid, static obstacle. It blocks movement, shots and sight, and is never stood on.
public struct Collider: Sendable, Equatable {
  /// The collider's volume.
  public enum Shape: Sendable, Equatable {
    /// A box rotated by `yaw` about its vertical centre line.
    case box(center: SIMD3<Float>, halfExtents: SIMD3<Float>, yaw: Float)
    /// A vertical cylinder standing on `base`.
    case cylinder(base: SIMD3<Float>, radius: Float, height: Float)
  }

  public var shape: Shape
  public var surface: Surface

  /// Creates a collider.
  public init(shape: Shape, surface: Surface) {
    self.shape = shape
    self.surface = surface
  }
}

/// A position (at the feet) and heading.
public struct SpawnPoint: Sendable, Equatable {
  public var position: SIMD3<Float>
  public var yaw: Float

  /// Creates a spawn point.
  public init(position: SIMD3<Float>, yaw: Float = 0) {
    self.position = position
    self.yaw = yaw
  }
}

/// The static level as the simulation and audio see it.
///
/// Every terrain impact reports `Surface.sand`, ground floors included. Collider and slab
/// impacts report their surface.
public struct LevelData: Sendable, Equatable {
  public var terrain: Heightfield
  /// World y of the still water surface.
  public var waterLevel: Float
  /// Actors cannot walk where `waterLevel - terrain height` exceeds this.
  public var maximumWadeDepth: Float
  public var colliders: [Collider]
  /// Upper floors, stairs, bridges and roofs.
  public var slabs: [Slab]
  public var playerSpawn: SpawnPoint
  public var enemySpawns: [SpawnPoint]
  /// Points along the shore where surf can be heard.
  public var surfPoints: [SIMD3<Float>]

  /// Creates level data.
  public init(
    terrain: Heightfield, waterLevel: Float, maximumWadeDepth: Float = 0.3,
    colliders: [Collider] = [], slabs: [Slab] = [], playerSpawn: SpawnPoint,
    enemySpawns: [SpawnPoint] = [], surfPoints: [SIMD3<Float>] = []
  ) {
    self.terrain = terrain
    self.waterLevel = waterLevel
    self.maximumWadeDepth = maximumWadeDepth
    self.colliders = colliders
    self.slabs = slabs
    self.playerSpawn = playerSpawn
    self.enemySpawns = enemySpawns
    self.surfPoints = surfPoints
  }

  /// The ground at `(x, z)` for an actor with its feet at `feet`: the highest of the terrain
  /// and the walkable slabs no more than a step above the feet. Rails and other slabs
  /// narrower than `Slab.narrowestFloor` are not walkable. See `Conventions`.
  ///
  /// This looks at every slab. A caller that asks often can gather the slabs near a point
  /// itself and apply `Slab.support`.
  public func groundHeight(x: Float, z: Float, feet: Float) -> Float {
    slabs.reduce(terrain.height(x: x, z: z)) { ground, slab in
      max(ground, slab.support(x: x, z: z, feet: feet) ?? ground)
    }
  }
}
