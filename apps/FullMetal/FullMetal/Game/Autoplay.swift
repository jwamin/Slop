#if DEBUG && os(macOS)
  import AppKit
  import FMCore
  import FMRender
  import Metal
  import SwiftUI

  /// `-FMAutoplay <directory>`: plays a won and a lost match unattended, writes screenshots
  /// and `report.txt` to the directory, then quits. Add `-FMMute` to run without the audio engine.
  ///
  /// Screenshots are the renderer's offscreen output with the interface drawn over it, not a
  /// capture of the window.
  final class Autoplay {
    let input = ScriptedInput()

    private enum Stage {
      case title, fighting, paused, won, losing, lost, done
    }

    private let directory: URL
    private let isMuted: Bool
    private var stage = Stage.title
    private var stageAge = 0.0
    private var shownScreen = AppScreen.title
    private var matchAge = 0.0
    private var hasPaused = false
    private var nextShot = 4.0
    private var shots = 0
    private weak var session: GameSession?
    private weak var loop: RenderLoop?
    private var recorder: AudioRecorder?
    private var intervals: [Double] = []
    private var costs: [Double] = []
    private var skippedFrames = 0
    private var texture: (any MTLTexture)?
    private var lines: [String] = []
    private var lastSize = CGSize.zero

    init?(arguments: [String]) {
      guard let flag = arguments.firstIndex(of: "-FMAutoplay"), flag + 1 < arguments.count else {
        return nil
      }
      directory = URL(filePath: arguments[flag + 1], directoryHint: .isDirectory)
      isMuted = arguments.contains("-FMMute")
      try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func listen(to audio: any GameAudio) -> any GameAudio {
      let recorder = AudioRecorder(audio: audio)
      self.recorder = recorder
      return recorder
    }

    func attach(session: GameSession, loop: RenderLoop) {
      self.session = session
      self.loop = loop
      session.ignoresFocusLoss = true
      input.script = { [weak self] duration in
        self?.next(duration) ?? InputFrame()
      }
      loop.onFrame = { [weak self] frame, layer, duration, cost in
        self?.record(frame, layer: layer, duration: duration, cost: cost)
      }
      NSApp.activate()
      Task {
        try? await Task.sleep(for: .seconds(240))
        finish(reason: "gave up after 240 s")
      }
    }

    // MARK: - Script

    private func next(_ duration: Double) -> InputFrame {
      guard let session else { return InputFrame() }
      stageAge += duration
      let screen = session.state.screen
      if screen != shownScreen {
        if case .ended = screen, let blast = recorder?.lastExplosion {
          log("end screen \(format((ContinuousClock.now - blast) / .seconds(1))) s after a blast")
        }
        if screen == .playing, shownScreen != .paused {
          recorder?.lastExplosion = nil
        }
        shownScreen = screen
      }
      switch stage {
      case .title:
        if stageAge > 1.5 {
          snap("title")
          enter(.fighting)
          return InputFrame(menu: [.select])
        }
      case .fighting:
        if screen == .ended(won: true) {
          enter(.won)
          return InputFrame()
        }
        if screen == .ended(won: false) {
          finish(reason: "the scripted player lost the first match")
          return InputFrame()
        }
        matchAge += duration
        if !hasPaused, matchAge > 9 {
          hasPaused = true
          enter(.paused)
          return InputFrame(pause: true)
        }
        if matchAge > nextShot {
          nextShot += 8
          snap("fight")
        }
        return ScriptedPlayer.input(
          snapshot: session.snapshot, camera: session.camera, deltaTime: duration)
      case .paused:
        if stageAge > 1.5 {
          snap("paused")
          enter(.fighting)
          return InputFrame(pause: true)
        }
      case .won:
        if stageAge > 2 {
          snap("won")
          log("first match: won after \(format(matchAge)) s of play")
          matchAge = 0
          enter(.losing)
          return InputFrame(menu: [.select])
        }
      case .losing:
        if screen == .ended(won: false) {
          enter(.lost)
        } else {
          matchAge += duration
        }
      case .lost:
        if stageAge > 2 {
          snap("lost")
          log("second match: lost after \(format(matchAge)) s of standing still")
          finish(reason: "completed")
        }
      case .done:
        break
      }
      return InputFrame()
    }

    private func enter(_ new: Stage) {
      stage = new
      stageAge = 0
    }

    // MARK: - Measurements

    private func record(
      _ frame: RenderFrame, layer: CAMetalLayer, duration: Double, cost: Duration
    ) {
      lastSize = layer.drawableSize
      // Writing a screenshot stalls the frames around it.
      if skippedFrames > 0 {
        skippedFrames -= 1
        return
      }
      if duration > 0 {
        intervals.append(duration * 1000)
        costs.append(cost / .milliseconds(1))
      }
    }

    private func finish(reason: String) {
      guard stage != .done, let loop else { return }
      stage = .done
      log("result: \(reason)")
      log("drawable: \(Int(lastSize.width))x\(Int(lastSize.height))")
      log("display link interval ms: \(summary(intervals))")
      log("main thread per frame ms (game and encoding): \(summary(costs))")
      log("GPU error: \(loop.renderer.gpuErrorDescription ?? "none")")
      tour()
      benchmarks()
      if let recorder {
        log("audio muted: \(isMuted)")
        log("audio frames: \(recorder.updates), pause changes: \(recorder.pauses)")
        for (name, count) in recorder.counts.sorted(by: { $0.key < $1.key }) {
          log("  event \(name): \(count)")
        }
      }
      let report = lines.joined(separator: "\n") + "\n"
      try? report.write(
        to: directory.appending(path: "report.txt"), atomically: true, encoding: .utf8)
      print(report)
      NSApp.terminate(nil)
    }

    // MARK: - Tour

    private struct Viewpoint {
      var name: String
      var position: SIMD3<Float>
      var yaw: Float
      var pitch: Float

      var camera: CameraPose { CameraPose(position: position, yaw: yaw, pitch: pitch) }
    }

    /// The generated building, whose layout the app does not otherwise need: the centre of
    /// the ring, and the height of the ground and of each floor above it.
    private static let ringCenter = SIMD2<Float>(0, 60)
    private static let floors: [Float] = [2.4, 7.4, 11.2, 15]
    /// The wing east of the northern atrium, from the middle of that atrium.
    private static let wing: Float = 0.56

    private static func ring(_ angle: Float, _ radius: Float, _ y: Float) -> SIMD3<Float> {
      SIMD3(ringCenter.x + radius * sin(angle), y, ringCenter.y - radius * cos(angle))
    }

    /// In a wing on `floor`, looking along it at the northern atrium.
    private static func wingView(_ name: String, floor: Int) -> Viewpoint {
      Viewpoint(
        name: name,
        position: ring(wing, 71, floors[floor] + ActorMetrics.playerEyeHeight),
        yaw: atan2(cos(wing), sin(wing)), pitch: -0.04)
    }

    /// Looks from places the script never goes.
    private static var views: [Viewpoint] {
      let eye = ActorMetrics.playerEyeHeight
      let ground = floors[0] + eye
      return [
        Viewpoint(name: "atrium-sea", position: SIMD3(0, ground, -11), yaw: 0, pitch: 0.1),
        Viewpoint(name: "atrium-court", position: SIMD3(0, ground, -11), yaw: .pi, pitch: 0.1),
        wingView("ground-wing", floor: 0),
        wingView("second-floor", floor: 1),
        wingView("third-floor", floor: 2),
        wingView("roof", floor: 3),
        Viewpoint(
          name: "roof-garden", position: ring(wing, 62, floors[3] + eye), yaw: .pi - wing,
          pitch: -0.35),
        // Each flight of stairs in the northern atrium, from its foot.
        Viewpoint(name: "stair-1", position: SIMD3(2.5, ground, -6.5), yaw: .pi / 2, pitch: 0.2),
        Viewpoint(
          name: "stair-2", position: SIMD3(-7, floors[1] + eye, -15.5), yaw: -.pi / 2,
          pitch: 0.15),
        Viewpoint(
          name: "stair-3", position: SIMD3(7, floors[2] + eye, -7.35), yaw: .pi / 2,
          pitch: 0.2),
        Viewpoint(name: "garden", position: SIMD3(0, ground, 8), yaw: .pi, pitch: 0.06),
        Viewpoint(name: "far-coast", position: SIMD3(14, 3.2, 166), yaw: 0.22, pitch: 0.12),
        Viewpoint(name: "aerial", position: SIMD3(0, 215, -135), yaw: .pi, pitch: -0.86),
      ]
    }

    private func tour() {
      for view in Self.views {
        guard let renderer = makeRenderer() else { return }
        write(still(view.camera), name: view.name, overlay: false, renderer: renderer)
      }
      for floor in [0, 3] {
        let name = floor == 0 ? "inside" : "roof"
        blast(
          Self.wingView("blast-\(name)", floor: floor),
          enemies: Self.targets(floor: floor, count: 1))
        blast(
          Self.wingView("blasts-\(name)", floor: floor),
          enemies: Self.targets(floor: floor, count: 8))
      }
      // Halfway up the first flight, where debris has a slope under it.
      blast(
        Viewpoint(
          name: "blast-stair",
          position: SIMD3(0, Self.floors[0] + 1.5 + ActorMetrics.playerEyeHeight, -6.5),
          yaw: .pi / 2, pitch: -0.15),
        enemies: [
          EnemyState(
            id: 999, position: SIMD3(-5.6, (Self.floors[0] + Self.floors[1]) / 2, -6.5),
            yaw: -.pi / 2, health: 0, activity: .dying,
            activityTime: Conventions.enemyDyingDuration)
        ])
    }

    private func still(
      _ camera: CameraPose, enemies: [EnemyState] = [], time: Double = 100,
      upscaling: UpscalingMode = .native
    ) -> RenderFrame {
      RenderFrame(
        snapshot: WorldSnapshot(enemies: enemies), camera: camera, time: time,
        settings: RenderSettings(upscaling: upscaling))
    }

    /// Enemies about to blow up, ahead of a wing view, clear of its columns.
    private static func targets(floor: Int, count: Int) -> [EnemyState] {
      let places: [(ahead: Float, radius: Float)] = [
        (5, 72.6), (7.5, 69.4), (9, 69.8), (11, 71.5), (13, 70), (15, 72), (17, 71), (20, 70.5),
      ]
      return places.prefix(count).enumerated().map { index, place in
        EnemyState(
          id: EntityID(1_000 + index),
          position: ring(wing - place.ahead / place.radius, place.radius, floors[floor]),
          yaw: atan2(cos(wing), sin(wing)) + .pi, health: 0, activity: .dying,
          activityTime: Conventions.enemyDyingDuration)
      }
    }

    /// Enemies just before they blow, and at moments after.
    private func blast(_ view: Viewpoint, enemies: [EnemyState]) {
      guard let renderer = makeRenderer() else { return }
      write(
        still(view.camera, enemies: enemies, time: 10), name: "\(view.name)-overload",
        overlay: false, renderer: renderer)
      // A blast starts with the first frame that no longer has its enemy.
      let start = 10.02
      render(still(view.camera, time: start), renderer: renderer)
      for age in [0.05, 0.2, 0.45, 1.0] {
        write(
          still(view.camera, time: start + age), name: "\(view.name)-\(Int(age * 1000))ms",
          overlay: false, renderer: renderer)
      }
    }

    // MARK: - Benchmarks

    /// GPU cost of frames as the game draws them (temporal upscaling), offscreen. One at a
    /// time gives the time of a whole frame, which bounds the GPU's from above; back to back
    /// shows the throughput.
    private func benchmarks() {
      let sizes = [lastSize, CGSize(width: 3456, height: 2234)]
      let scenes: [(name: String, floor: Int, blasts: Int)] = [
        ("inside", 0, 0), ("inside, 8 blasts", 0, 8), ("roof", 3, 0), ("roof, 8 blasts", 3, 8),
      ]
      for size in sizes {
        lastSize = size
        for scene in scenes {
          do {
            try benchmark(scene.name, floor: scene.floor, blasts: scene.blasts)
          } catch {
            log("benchmark \(scene.name) failed: \(error)")
          }
        }
      }
    }

    private func benchmark(_ name: String, floor: Int, blasts: Int) throws {
      guard let renderer = makeRenderer(), let texture = offscreenTexture() else { return }
      let camera = Self.wingView(name, floor: floor).camera
      let enemies = Self.targets(floor: floor, count: blasts)
      var time = 0.0
      var index = 0
      func draw() throws {
        // A new set every 45 frames keeps all the shockwaves going.
        let isArming = index % 45 == 0
        try renderer.render(
          still(camera, enemies: isArming ? enemies : [], time: time, upscaling: .temporal),
          into: texture)
        index += 1
        time += 1.0 / 60.0
      }
      for _ in 0..<60 { try draw() }
      try renderer.waitUntilIdle()

      var each: [Double] = []
      for _ in 0..<180 {
        let start = ContinuousClock.now
        try draw()
        try renderer.waitUntilIdle()
        each.append((ContinuousClock.now - start) / .milliseconds(1))
      }
      let count = 180
      let start = ContinuousClock.now
      for _ in 0..<count { try draw() }
      try renderer.waitUntilIdle()
      let throughput = (ContinuousClock.now - start) / .milliseconds(1) / Double(count)
      log("\(name) at \(texture.width)x\(texture.height)")
      log("  one frame at a time ms: \(summary(each))")
      log("  back to back ms per frame: \(format(throughput))")
    }

    // MARK: - Screenshots

    private func snap(_ name: String) {
      guard let session, let renderer = makeRenderer() else { return }
      let frame = RenderFrame(
        snapshot: session.snapshot, camera: session.camera, time: 100,
        settings: RenderSettings(upscaling: .native))
      write(frame, name: name, overlay: true, renderer: renderer)
      skippedFrames = 4
    }

    private func makeRenderer() -> Renderer? {
      do {
        return try loop?.makeRenderer()
      } catch {
        log("renderer failed: \(error)")
        return nil
      }
    }

    private func offscreenTexture() -> (any MTLTexture)? {
      let width = Int(lastSize.width)
      let height = Int(lastSize.height)
      guard width > 0, height > 0 else { return nil }
      if let texture, texture.width == width, texture.height == height {
        return texture
      }
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: Renderer.outputPixelFormat, width: width, height: height, mipmapped: false)
      descriptor.usage = .renderTarget
      descriptor.storageMode = .shared
      texture = MTLCreateSystemDefaultDevice()?.makeTexture(descriptor: descriptor)
      return texture
    }

    private func render(_ frame: RenderFrame, renderer: Renderer) {
      guard let texture = offscreenTexture() else { return }
      do {
        try renderer.render(frame, into: texture)
      } catch {
        log("render failed: \(error)")
      }
    }

    private func write(_ frame: RenderFrame, name: String, overlay: Bool, renderer: Renderer) {
      guard let session, let texture = offscreenTexture() else { return }
      do {
        try renderer.render(frame, into: texture)
        try renderer.waitUntilIdle()
      } catch {
        log("screenshot \(name) failed: \(error)")
        return
      }
      let width = texture.width
      let height = texture.height
      var pixels = [UInt8](repeating: 0, count: width * height * 4)
      texture.getBytes(
        &pixels, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height),
        mipmapLevel: 0)
      let info =
        CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
      guard let space = CGColorSpace(name: CGColorSpace.sRGB),
        let context = CGContext(
          data: &pixels, width: width, height: height, bitsPerComponent: 8,
          bytesPerRow: width * 4, space: space, bitmapInfo: info)
      else { return }
      if overlay {
        let scale: CGFloat = 2
        let size = CGSize(width: CGFloat(width) / scale, height: CGFloat(height) / scale)
        let renderer = ImageRenderer(
          content: GameOverlayView(
            screen: session.state.screen, devices: session.state.devices, hud: session.hud,
            selection: .constant(session.selection), perform: { _ in }
          )
          .frame(width: size.width, height: size.height))
        renderer.scale = scale
        if let image = renderer.cgImage {
          context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
      }
      shots += 1
      let url = directory.appending(path: String(format: "%02d-%@.png", shots, name))
      if let image = context.makeImage(),
        let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
      {
        try? data.write(to: url)
      }
    }

    private func log(_ line: String) {
      lines.append(line)
    }

    private func format(_ value: Double) -> String {
      value.formatted(.number.precision(.fractionLength(2)))
    }

    private func summary(_ values: [Double]) -> String {
      guard !values.isEmpty else { return "no samples" }
      let sorted = values.sorted()
      func percentile(_ fraction: Double) -> Double {
        sorted[Int(Double(sorted.count - 1) * fraction)]
      }
      let mean = values.reduce(0, +) / Double(values.count)
      return "n=\(values.count) mean=\(format(mean)) p50=\(format(percentile(0.5))) "
        + "p95=\(format(percentile(0.95))) p99=\(format(percentile(0.99))) "
        + "max=\(format(percentile(1)))"
    }
  }

  /// Counts what reaches the sound system, and passes it on.
  private final class AudioRecorder: GameAudio {
    private let audio: any GameAudio
    private(set) var counts: [String: Int] = [:]
    private(set) var updates = 0
    private(set) var pauses = 0
    var lastExplosion: ContinuousClock.Instant?

    init(audio: any GameAudio) {
      self.audio = audio
    }

    func setPaused(_ paused: Bool) {
      pauses += 1
      audio.setPaused(paused)
    }

    func update(listener: CameraPose, events: [GameEvent]) {
      updates += 1
      for event in events {
        let name = String(String(describing: event).prefix { $0 != "(" })
        counts[name, default: 0] += 1
        if case .enemyExploded = event { lastExplosion = .now }
      }
      audio.update(listener: listener, events: events)
    }
  }
#endif
