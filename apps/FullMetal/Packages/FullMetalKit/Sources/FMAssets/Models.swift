import FMCore
import simd

/// The moving models. Each is one mesh per material, in model space.
enum Models {
  /// A rogue maintenance walker: reverse-jointed legs, a hunched armoured body, one red eye
  /// and two cutting arms. Fits the enemy's collision cylinder.
  static func enemy() -> [Material: MeshBuilder] {
    var shell = MeshBuilder()
    var frame = MeshBuilder()
    var eye = MeshBuilder()
    var vent = MeshBuilder()
    for side: Float in [-1, 1] {
      let hip = SIMD3<Float>(side * 0.17, 0.88, 0.04)
      let knee = SIMD3<Float>(side * 0.27, 0.56, -0.2)
      let ankle = SIMD3<Float>(side * 0.27, 0.2, 0.17)
      let toe = SIMD3<Float>(side * 0.28, 0.05, -0.02)
      frame.tube(from: hip, to: knee, radius: 0.07, endRadius: 0.055)
      frame.tube(from: knee, to: ankle, radius: 0.05, endRadius: 0.04)
      frame.tube(from: ankle, to: toe, radius: 0.045)
      for joint in [hip, knee, ankle] {
        frame.ellipsoid(center: joint, radii: SIMD3(repeating: 0.08), sides: 10, stacks: 6)
      }
      shell.box(
        center: (hip + knee) / 2 + SIMD3(side * 0.05, 0.03, 0), half: SIMD3(0.055, 0.2, 0.09),
        bevel: 0.035, rotation: .pitch(0.64))
      shell.box(
        center: (knee + ankle) / 2 + SIMD3(side * 0.03, 0, -0.04), half: SIMD3(0.045, 0.17, 0.05),
        bevel: 0.025, rotation: .pitch(-0.8))
      for spread: Float in [-0.09, 0.09] {
        frame.box(
          center: SIMD3(side * 0.28 + spread, 0.035, -0.1), half: SIMD3(0.035, 0.035, 0.13),
          bevel: 0.015, rotation: .yaw(-spread * 2.5))
      }

      // Shoulder pod and arm.
      let shoulder = SIMD3<Float>(side * 0.32, 1.42, 0.03)
      let elbow = SIMD3<Float>(side * 0.39, 1.08, 0.06)
      let wrist = SIMD3<Float>(side * 0.29, 1.0, -0.2)
      shell.ellipsoid(
        center: shoulder + SIMD3(side * 0.01, 0.07, 0), radii: SIMD3(0.13, 0.15, 0.19),
        rotation: .roll(-side * 0.35))
      frame.ellipsoid(center: shoulder, radii: SIMD3(repeating: 0.09), sides: 10, stacks: 6)
      frame.tube(from: shoulder, to: elbow, radius: 0.052)
      frame.ellipsoid(center: elbow, radii: SIMD3(repeating: 0.062), sides: 8, stacks: 5)
      shell.tube(from: elbow, to: wrist, radius: 0.075, endRadius: 0.055, sides: 7)
      for blade: Float in [-1, 1] {
        frame.tube(
          from: wrist + SIMD3(0, blade * 0.035, 0), to: wrist + SIMD3(0, blade * 0.09, -0.09),
          radius: 0.025, sides: 5)
        frame.tube(
          from: wrist + SIMD3(0, blade * 0.09, -0.09), to: wrist + SIMD3(0, blade * 0.01, -0.15),
          radius: 0.022, endRadius: 0.004, sides: 5)
      }
      vent.ellipsoid(center: wrist, radii: SIMD3(repeating: 0.04), sides: 8, stacks: 4)
      // Back vents.
      for i in 0..<3 {
        vent.box(
          center: SIMD3(side * 0.11, 1.22 + Float(i) * 0.09, 0.31), half: SIMD3(0.07, 0.018, 0.02))
      }
    }
    frame.box(center: SIMD3(0, 0.9, 0.04), half: SIMD3(0.18, 0.09, 0.13), bevel: 0.05)
    frame.tube(from: SIMD3(0, 0.95, 0.05), to: SIMD3(0, 1.18, 0.04), radius: 0.09)
    frame.torus(center: SIMD3(0, 1.05, 0.05), radius: 0.11, thickness: 0.025, segments: 16)
    shell.box(
      center: SIMD3(0, 1.34, 0.06), half: SIMD3(0.25, 0.22, 0.21), bevel: 0.11,
      rotation: .pitch(-0.18))
    frame.box(center: SIMD3(0, 1.3, -0.13), half: SIMD3(0.14, 0.11, 0.05), bevel: 0.03)
    vent.torus(
      center: SIMD3(0, 1.3, -0.185), radius: 0.055, thickness: 0.012, rotation: .pitch(.pi / 2),
      segments: 16, sides: 6)
    // Head, thrust forward below the shoulders' crest.
    shell.ellipsoid(center: SIMD3(0, 1.62, -0.11), radii: SIMD3(0.17, 0.12, 0.2))
    frame.box(center: SIMD3(0, 1.59, -0.27), half: SIMD3(0.12, 0.06, 0.05), bevel: 0.03)
    eye.ellipsoid(center: SIMD3(0, 1.595, -0.32), radii: SIMD3(0.052, 0.045, 0.03))
    frame.torus(
      center: SIMD3(0, 1.595, -0.322), radius: 0.062, thickness: 0.014,
      rotation: .pitch(.pi / 2), segments: 16, sides: 6)
    frame.tube(
      from: SIMD3(0.09, 1.68, -0.04), to: SIMD3(0.15, 1.8, 0.1), radius: 0.012,
      endRadius: 0.004, sides: 5, caps: false)
    frame.tube(from: SIMD3(0, 1.42, 0), to: SIMD3(0, 1.6, -0.08), radius: 0.07)
    return [.enemyShell: shell, .enemyFrame: frame, .enemyEye: eye, .enemyVent: vent]
  }

  /// A compact energy carbine and gloved hands, in view space.
  static func weapon() -> [Material: MeshBuilder] {
    var shell = MeshBuilder()
    var frame = MeshBuilder()
    var glow = MeshBuilder()
    var glove = MeshBuilder()
    let x: Float = 0.17
    let y: Float = -0.185
    func at(_ dx: Float, _ dy: Float, _ z: Float) -> SIMD3<Float> { SIMD3(x + dx, y + dy, z) }

    shell.box(center: at(0, 0.005, -0.47), half: SIMD3(0.037, 0.048, 0.14), bevel: 0.018)
    shell.box(center: at(0, 0.022, -0.66), half: SIMD3(0.029, 0.028, 0.065), bevel: 0.012)
    frame.box(center: at(0, -0.022, -0.65), half: SIMD3(0.025, 0.018, 0.09), bevel: 0.008)
    frame.box(center: at(0, -0.01, -0.31), half: SIMD3(0.028, 0.042, 0.035), bevel: 0.012)
    frame.tube(from: at(0, 0.008, -0.6), to: at(0, 0.008, -0.82), radius: 0.016, sides: 12)
    frame.tube(from: at(0, 0.008, -0.8), to: at(0, 0.008, -0.85), radius: 0.025, sides: 12)
    for i in 0..<3 {
      glow.torus(
        center: at(0, 0.008, -0.73 - Float(i) * 0.022), radius: 0.019, thickness: 0.004,
        rotation: .pitch(.pi / 2), segments: 16, sides: 6)
    }
    // Top rail and open sight.
    frame.box(center: at(0, 0.06, -0.47), half: SIMD3(0.014, 0.008, 0.13), bevel: 0.003)
    for i in 0..<9 {
      frame.box(center: at(0, 0.071, -0.36 - Float(i) * 0.027), half: SIMD3(0.015, 0.004, 0.007))
    }
    for side: Float in [-1, 1] {
      frame.box(center: at(side * 0.016, 0.086, -0.37), half: SIMD3(0.005, 0.014, 0.008))
      glow.box(center: at(side * 0.0385, 0.014, -0.47), half: SIMD3(0.002, 0.008, 0.1))
    }
    glow.box(center: at(0, 0.088, -0.69), half: SIMD3(0.003, 0.012, 0.004))
    frame.box(center: at(0, 0.062, -0.69), half: SIMD3(0.008, 0.016, 0.012), bevel: 0.003)
    // Energy cell and grip.
    frame.box(
      center: at(0, -0.08, -0.51), half: SIMD3(0.024, 0.055, 0.036), bevel: 0.01,
      rotation: .pitch(0.18))
    for side: Float in [-1, 1] {
      glow.box(
        center: at(side * 0.025, -0.078, -0.51), half: SIMD3(0.002, 0.035, 0.009),
        rotation: .pitch(0.18))
    }
    frame.box(
      center: at(0, -0.085, -0.36), half: SIMD3(0.022, 0.06, 0.027), bevel: 0.012,
      rotation: .pitch(-0.3))
    // Hands: the right on the grip, the left under the fore-end.
    glove.ellipsoid(center: at(0.012, -0.07, -0.355), radii: SIMD3(0.04, 0.045, 0.05))
    glove.tube(
      from: at(0.02, -0.085, -0.33), to: at(0.11, -0.2, -0.16), radius: 0.036, endRadius: 0.05,
      sides: 10)
    glove.ellipsoid(center: at(-0.012, -0.05, -0.625), radii: SIMD3(0.042, 0.032, 0.055))
    for i in 0..<4 {
      let z = -0.595 - Float(i) * 0.022
      glove.tube(from: at(-0.04, -0.05, z), to: at(-0.035, 0.004, z), radius: 0.01, sides: 6)
    }
    glove.tube(
      from: at(-0.02, -0.065, -0.61), to: at(-0.16, -0.2, -0.3), radius: 0.033,
      endRadius: 0.05, sides: 10)
    shell.tube(
      from: at(0.065, -0.142, -0.235), to: at(0.11, -0.2, -0.16), radius: 0.052, sides: 10)
    shell.tube(
      from: at(-0.1, -0.142, -0.43), to: at(-0.16, -0.2, -0.3), radius: 0.05, sides: 10)
    return [.weaponShell: shell, .weaponFrame: frame, .weaponGlow: glow, .glove: glove]
  }

  /// A scorch with a hot centre and flying sparks, +y along the surface normal.
  static func impact() -> [Material: MeshBuilder] {
    var scorch = MeshBuilder()
    var spark = MeshBuilder()
    var generator = SeededGenerator(seed: 0x5BA6)
    let points = 14
    var rim: [SIMD3<Float>] = []
    for i in 0..<points {
      let angle = Float(i) / Float(points) * 2 * .pi
      let radius = generator.float(in: 0.07...0.13)
      rim.append(SIMD3(cos(angle) * radius, 0.006, sin(angle) * radius))
    }
    for i in 0..<points {
      scorch.triangle(
        SIMD3(0, 0.008, 0), rim[i], rim[(i + 1) % points], outward: SIMD3(0, 1, 0))
    }
    spark.ellipsoid(
      center: SIMD3(0, 0.016, 0), radii: SIMD3(0.032, 0.014, 0.032), sides: 8, stacks: 4)
    for i in 0..<9 {
      let angle = Float(i) / 9 * 2 * .pi + generator.float(in: -0.3...0.3)
      let direction = simd_normalize(
        SIMD3(cos(angle), generator.float(in: 0.4...1.6), sin(angle)))
      let start = direction * 0.05
      spark.tube(
        from: start, to: start + direction * generator.float(in: 0.05...0.16), radius: 0.007,
        endRadius: 0.001, sides: 4)
    }
    return [.scorch: scorch, .spark: spark]
  }

  /// One broken piece of a walker: a torn armour plate with a bent strut and a live cable end,
  /// about a hand across and centred on its origin.
  static func debris() -> [Material: MeshBuilder] {
    var shell = MeshBuilder()
    var frame = MeshBuilder()
    var vent = MeshBuilder()
    shell.box(
      center: SIMD3(0, 0.012, 0), half: SIMD3(0.085, 0.022, 0.06), bevel: 0.015,
      rotation: .roll(0.2))
    shell.box(
      center: SIMD3(0.055, -0.012, 0.035), half: SIMD3(0.045, 0.018, 0.035), bevel: 0.01,
      rotation: .yaw(0.7) * .roll(-0.5))
    frame.tube(
      from: SIMD3(-0.1, -0.03, -0.03), to: SIMD3(0.02, -0.01, 0.01), radius: 0.018, sides: 6)
    frame.tube(
      from: SIMD3(0.02, -0.01, 0.01), to: SIMD3(0.07, -0.045, -0.06), radius: 0.015,
      endRadius: 0.006, sides: 6)
    vent.ellipsoid(
      center: SIMD3(-0.098, -0.028, -0.03), radii: SIMD3(repeating: 0.022), sides: 8, stacks: 4)
    return [.enemyShell: shell, .enemyFrame: frame, .enemyVent: vent]
  }
}
