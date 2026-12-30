import FMCore
import FMShaderTypes
import simd

/// One moving instance to draw this frame.
struct DynamicInstance {
  var mesh: Int
  var material: Int
  var model: simd_float4x4
  var previousModel: simd_float4x4
  var highlight: Float
}

/// What the previously rendered frame looked like, for motion vectors.
///
/// History is dropped on the first frame and when the snapshot's `epoch` changes.
struct FrameHistory {
  private enum Key: Hashable {
    case enemy(EntityID, part: Int)
    case weapon(part: Int)
    case impact(EntityID, part: Int)
    case debris(EntityID, fragment: Int, part: Int)
  }

  /// The camera matrices and moving instances of one frame.
  struct Step {
    var view: simd_float4x4
    var projection: simd_float4x4
    var viewProjection: simd_float4x4
    var previousViewProjection: simd_float4x4
    var instances: [DynamicInstance]
    /// Explosions bending the picture, at most `FM_MAX_SHOCKWAVES`; none with reduced motion.
    var shockwaves: [FMShockwave]
    /// The explosions' own lights, besides the level's.
    var lights: [FMPointLight]
    /// Seconds since the previous frame; 0 when paused or without history.
    var deltaTime: Float
    /// True when temporal effects must discard what they accumulated.
    var isReset: Bool
  }

  private var models: [Key: simd_float4x4] = [:]
  private var viewProjection: simd_float4x4?
  private var epoch: UInt32 = 0
  private var time: Double = 0
  private var bob = WeaponBob()
  private var playerPosition = SIMD3<Float>.zero
  private var explosions = Explosions()

  mutating func advance(
    _ frame: RenderFrame, parts: [ModelKind: [MeshInstance]], aspectRatio: Float,
    level: LevelData? = nil
  ) -> Step {
    let snapshot = frame.snapshot
    let isReset = viewProjection == nil || snapshot.epoch != epoch
    if isReset {
      models = [:]
      bob = WeaponBob()
      explosions = Explosions()
    }
    let reducesMotion = frame.settings.reducesMotion
    let player = snapshot.player
    if !isReset {
      let step = player.position - playerPosition
      bob.advance(
        distance: simd_length(SIMD2(step.x, step.z)), deltaTime: Float(max(0, frame.time - time)),
        isAirborne: player.isAirborne)
    }
    if reducesMotion { bob = WeaponBob() }
    explosions.advance(enemies: snapshot.enemies, time: frame.time, level: level)

    let camera = frame.camera
    let cameraToWorld =
      simd_float4x4(translation: camera.position) * simd_float4x4(yaw: camera.yaw)
      * simd_float4x4(pitch: camera.pitch)
    let view = cameraToWorld.inverse
    let projection = simd_float4x4.reverseZPerspective(
      verticalFieldOfView: camera.verticalFieldOfView, aspectRatio: aspectRatio,
      near: camera.nearPlane)
    let current = projection * view

    var instances: [DynamicInstance] = []
    var next: [Key: simd_float4x4] = [:]
    func add(_ key: Key, _ part: MeshInstance, model: simd_float4x4, highlight: Float = 0) {
      next[key] = model
      instances.append(
        DynamicInstance(
          mesh: part.mesh, material: part.material, model: model,
          previousModel: models[key] ?? model, highlight: highlight))
    }

    for enemy in snapshot.enemies {
      let root =
        simd_float4x4(translation: enemy.position) * simd_float4x4(yaw: enemy.yaw)
      // Above 1 the cell overloads; reduced motion keeps that glow soft.
      let overload = Explosions.overload(enemy) * (reducesMotion ? 0.35 : 1)
      let highlight =
        overload > 0 ? 1 + overload : max(0, 1 - enemy.secondsSinceHit / 0.15)
      for (index, part) in (parts[.enemy] ?? []).enumerated() {
        add(
          .enemy(enemy.id, part: index), part, model: root * part.transform,
          highlight: highlight)
      }
    }
    for impact in snapshot.impacts {
      let rotation = simd_float4x4(simd_quatf(from: SIMD3(0, 1, 0), to: impact.normal))
      let root = simd_float4x4(translation: impact.position) * rotation
      for (index, part) in (parts[.impact] ?? []).enumerated() {
        add(.impact(impact.id, part: index), part, model: root * part.transform)
      }
    }
    for fragment in explosions.fragments(time: frame.time) {
      let heat = fragment.heat * (reducesMotion ? 0.1 : 0.3)
      for (index, part) in (parts[.debris] ?? []).enumerated() {
        add(
          .debris(fragment.enemy, fragment: fragment.index, part: index), part,
          model: fragment.transform * part.transform, highlight: heat)
      }
    }
    // The weapon is authored in view space. With `previousModel` built from the previous view,
    // it stays still on screen and its motion vectors show only its own recoil and bob.
    let kick = max(0, 1 - snapshot.weapon.secondsSinceShot / 0.12)
    let recoil = simd_float4x4(translation: SIMD3(0, 0.01 * kick, 0.05 * kick))
    for (index, part) in (parts[.weapon] ?? []).enumerated() {
      add(
        .weapon(part: index), part,
        model: cameraToWorld * simd_float4x4(translation: bob.offset) * recoil * part.transform)
    }

    let step = Step(
      view: view, projection: projection, viewProjection: current,
      previousViewProjection: isReset ? current : viewProjection ?? current,
      instances: instances,
      shockwaves: reducesMotion ? [] : explosions.shockwaves(time: frame.time),
      lights: explosions.lights(time: frame.time, intensity: reducesMotion ? 8 : 28),
      deltaTime: isReset ? 0 : Float(max(0, frame.time - time)),
      isReset: isReset)

    models = next
    viewProjection = current
    epoch = snapshot.epoch
    time = frame.time
    playerPosition = player.position
    return step
  }
}
