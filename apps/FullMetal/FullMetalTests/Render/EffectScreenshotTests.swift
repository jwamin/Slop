#if !targetEnvironment(simulator)
  import CoreGraphics
  import FMAssets
  import FMCore
  import FMRender
  import FMShaderTypes
  import Foundation
  import ImageIO
  import Metal
  import Testing
  import simd

  /// Writes pictures of an explosion and of the weapon bob in the generated world, for a person
  /// to look at, into the directory `FM_EFFECT_SHOTS` names.
  @Suite(.serialized)
  struct EffectScreenshotTests {
    private static let width = 1600
    private static let height = 900

    /// The generated world, with a stand-in debris model if it has none yet.
    private func makeWorld() -> WorldData {
      var world = WorldGenerator.makeWorld()
      guard world.scene.models[.debris] == nil, let part = world.scene.models[.enemy]?.first
      else { return world }
      // A torn plate: a flat, lopsided tetrahedron.
      let corners: [SIMD3<Float>] = [
        SIMD3(-0.13, 0, -0.08), SIMD3(0.15, 0.01, -0.02), SIMD3(-0.03, -0.01, 0.13),
        SIMD3(0, 0.06, 0),
      ]
      var mesh = MeshData(vertices: [], indices: [])
      for face in [[0, 1, 2], [0, 3, 1], [1, 3, 2], [2, 3, 0]] {
        let points = face.map { corners[$0] }
        let normal = simd_normalize(
          simd_cross(points[1] - points[0], points[2] - points[0]))
        mesh.indices += (0..<3).map { UInt32(mesh.vertices.count + $0) }
        mesh.vertices += points.map { FMVertex(position: $0, normal: normal, uv: .zero) }
      }
      world.scene.models[.debris] = [
        MeshInstance(mesh: world.scene.meshes.count, material: part.material)
      ]
      world.scene.meshes.append(mesh)
      return world
    }

    private func picture(of texture: any MTLTexture) throws -> CGImage {
      var bytes = [UInt8](repeating: 0, count: texture.width * texture.height * 4)
      texture.getBytes(
        &bytes, bytesPerRow: texture.width * 4,
        from: MTLRegionMake2D(0, 0, texture.width, texture.height), mipmapLevel: 0)
      let info = CGBitmapInfo(
        rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue
          | CGBitmapInfo.byteOrder32Little.rawValue)
      let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
      let provider = try #require(CGDataProvider(data: Data(bytes) as CFData))
      return try #require(
        CGImage(
          width: texture.width, height: texture.height, bitsPerComponent: 8, bitsPerPixel: 32,
          bytesPerRow: texture.width * 4,
          space: space, bitmapInfo: info, provider: provider, decode: nil,
          shouldInterpolate: false, intent: .defaultIntent))
    }

    private func write(_ image: CGImage, to url: URL) throws {
      let destination = try #require(
        CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
      CGImageDestinationAddImage(destination, image, nil)
      #expect(CGImageDestinationFinalize(destination))
    }

    /// Two columns of pictures at half size, read left to right.
    private func sheet(_ images: [CGImage]) throws -> CGImage {
      let size = (width: Self.width / 2, height: Self.height / 2)
      let rows = (images.count + 1) / 2
      let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
      let context = try #require(
        CGContext(
          data: nil, width: size.width * 2 + 4, height: rows * (size.height + 4),
          bitsPerComponent: 8, bytesPerRow: 0,
          space: space,
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
      for (index, image) in images.enumerated() {
        context.draw(
          image,
          in: CGRect(
            x: (index % 2) * (size.width + 4), y: (rows - 1 - index / 2) * (size.height + 4),
            width: size.width, height: size.height))
      }
      return try #require(context.makeImage())
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["FM_EFFECT_SHOTS"] != nil))
    func writesExplosionAndBobPictures() throws {
      let directory = URL(
        filePath: try #require(ProcessInfo.processInfo.environment["FM_EFFECT_SHOTS"]))
      let device = try #require(MTLCreateSystemDefaultDevice())
      let library = try #require(device.makeDefaultLibrary())
      let world = makeWorld()
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: Renderer.outputPixelFormat, width: Self.width, height: Self.height,
        mipmapped: false)
      descriptor.usage = .renderTarget
      descriptor.storageMode = .shared
      let output = try #require(device.makeTexture(descriptor: descriptor))

      let spawn = world.level.playerSpawn
      let forward = SIMD3<Float>(-sin(spawn.yaw), 0, -cos(spawn.yaw))
      var feet = spawn.position
      let camera = CameraPose(
        position: spawn.position + SIMD3(0, ActorMetrics.playerEyeHeight, 0), yaw: spawn.yaw,
        pitch: -0.04)

      func snapshot(dyingFor age: Float?) -> WorldSnapshot {
        WorldSnapshot(
          epoch: 1, player: PlayerState(position: spawn.position),
          enemies: age.map {
            [
              EnemyState(
                id: 3, position: feet, yaw: spawn.yaw + .pi, activity: .dying, activityTime: $0)
            ]
          } ?? [])
      }

      let ages = [0.03, 0.1, 0.18, 0.28, 0.42, 0.6, 1.0]
      // At fighting range, where the camera ends up inside the shell, as well as further off.
      for (name, upscaling, distance) in [
        ("native", UpscalingMode.native, Float(6.5)), ("temporal", .temporal, 6.5),
        ("close", .temporal, 1.8),
      ] {
        feet = spawn.position + forward * distance
        feet.y = world.level.groundHeight(x: feet.x, z: feet.z, feet: spawn.position.y)
        let renderer = try Renderer(
          resources: RendererResources(device: device, library: library, world: world))
        let settings = RenderSettings(upscaling: upscaling)
        var time = 0.0
        func draw(_ snapshot: WorldSnapshot) throws {
          try renderer.render(
            RenderFrame(snapshot: snapshot, camera: camera, time: time, settings: settings),
            into: output)
        }
        func keep() throws -> CGImage {
          try renderer.waitUntilIdle()
          return try picture(of: output)
        }
        var shots: [CGImage] = []
        for _ in 0..<30 {
          try draw(snapshot(dyingFor: 0.5))
          time += 1.0 / 60
        }
        try draw(snapshot(dyingFor: 0.98))
        shots.append(try keep())
        let blast = time
        for age in ages {
          while time < blast + age - 0.002 {
            time += min(1.0 / 60, blast + age - time)
            try draw(snapshot(dyingFor: nil))
          }
          if time == blast { try draw(snapshot(dyingFor: nil)) }
          shots.append(try keep())
        }
        for (index, shot) in shots.enumerated() {
          try write(shot, to: directory.appending(path: "explosion-\(name)-\(index).png"))
        }
        try write(sheet(shots), to: directory.appending(path: "explosion-\(name)-sheet.png"))
      }

      // Walking on the spot: the camera stays while the player's position advances.
      let renderer = try Renderer(
        resources: RendererResources(device: device, library: library, world: world))
      var distance: Float = 0
      var shots: [CGImage] = []
      for index in 0..<200 {
        let speed: Float = index < 10 ? 0 : index < 100 ? 4.5 : 7
        distance += speed / 60
        var walking = snapshot(dyingFor: nil)
        walking.player.position += forward * distance
        try renderer.render(
          RenderFrame(snapshot: walking, camera: camera, time: Double(index) / 60),
          into: output)
        // Rest, then the two ends and middle of the eight, walking and then sprinting.
        if [9, 54, 64, 75, 86, 150, 165, 180].contains(index) {
          try renderer.waitUntilIdle()
          shots.append(try picture(of: output))
        }
      }
      try write(sheet(shots), to: directory.appending(path: "bob-sheet.png"))
    }
  }
#endif
