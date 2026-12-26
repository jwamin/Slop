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
      guard stage != .done, let loop, let session else { return }
      stage = .done
      log("result: \(reason)")
      log("drawable: \(Int(lastSize.width))x\(Int(lastSize.height))")
      log("display link interval ms: \(summary(intervals))")
      log("main thread per frame ms (game and encoding): \(summary(costs))")
      log("GPU error: \(loop.renderer.gpuErrorDescription ?? "none")")
      benchmark(session: session, loop: loop)
      atrium(session: session)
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

    /// Frames drawn back to back offscreen, which shows the headroom that pacing hides.
    private func benchmark(session: GameSession, loop: RenderLoop) {
      guard let texture = offscreenTexture() else { return }
      let frame = RenderFrame(
        snapshot: session.snapshot, camera: session.camera, time: 100)
      let count = 120
      do {
        let start = ContinuousClock.now
        for _ in 0..<count {
          try loop.renderer.render(frame, into: texture)
        }
        try loop.renderer.waitUntilIdle()
        let each = (ContinuousClock.now - start) / .milliseconds(1) / Double(count)
        log("offscreen throughput ms per frame: \(format(each))")
      } catch {
        log("offscreen benchmark failed: \(error)")
      }
    }

    /// Looks from places the script never goes: the atrium, the garden, the far coast and
    /// above.
    private func atrium(session: GameSession) {
      let eye = 2.4 + ActorMetrics.playerEyeHeight
      let views: [(String, SIMD3<Float>, yaw: Float, pitch: Float)] = [
        ("atrium-sea", SIMD3(0, eye, -11), 0, 0.1),
        ("atrium-court", SIMD3(0, eye, -11), .pi, 0.1),
        ("garden", SIMD3(0, eye, 8), .pi, 0.06),
        ("far-coast", SIMD3(14, 3.2, 166), 0.22, 0.12),
        ("aerial", SIMD3(0, 215, -135), .pi, -0.86),
      ]
      for (name, position, yaw, pitch) in views {
        let frame = RenderFrame(
          snapshot: session.snapshot,
          camera: CameraPose(position: position, yaw: yaw, pitch: pitch), time: 100,
          settings: RenderSettings(upscaling: .native))
        write(frame, name: name, overlay: false)
      }
    }

    // MARK: - Screenshots

    private func snap(_ name: String) {
      guard let session else { return }
      let frame = RenderFrame(
        snapshot: session.snapshot, camera: session.camera, time: 100,
        settings: RenderSettings(upscaling: .native))
      write(frame, name: name, overlay: true)
      skippedFrames = 4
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

    private func write(_ frame: RenderFrame, name: String, overlay: Bool) {
      guard let loop, let session, let texture = offscreenTexture() else { return }
      do {
        try loop.renderer.render(frame, into: texture)
        try loop.renderer.waitUntilIdle()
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
      }
      audio.update(listener: listener, events: events)
    }
  }
#endif
