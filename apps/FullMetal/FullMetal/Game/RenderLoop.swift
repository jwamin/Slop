/// How often a failed renderer may be replaced. A long run of good frames restores the
/// allowance, so that rare errors far apart never add up to giving up.
nonisolated struct RebuildBudget {
  static let maximum = 3
  /// About ten seconds at 60 frames per second.
  static let goodFramesToRecover = 600

  private(set) var used = 0
  private var goodFrames = 0

  mutating func frameDrawn() {
    guard used > 0 else { return }
    goodFrames += 1
    if goodFrames >= Self.goodFramesToRecover {
      used = 0
      goodFrames = 0
    }
  }

  /// Takes one rebuild, or returns false when none is left.
  mutating func spend() -> Bool {
    goodFrames = 0
    guard used < Self.maximum else { return false }
    used += 1
    return true
  }
}

#if !targetEnvironment(simulator)
  import FMCore
  import FMRender
  import OSLog
  import QuartzCore

  /// Advances the game and draws it, paced by a `CAMetalDisplayLink` on the main run loop.
  final class RenderLoop: NSObject, @MainActor CAMetalDisplayLinkDelegate {
    private let session: GameSession
    private let resources: RendererResources
    private(set) var renderer: Renderer
    private var link: CAMetalDisplayLink?
    private var lastTimestamp: CFTimeInterval?
    private var budget = RebuildBudget()
    private var layer: CAMetalLayer?

    /// Called when drawing cannot continue.
    var onFailure: (() -> Void)?
    #if DEBUG
      /// Called after each drawn frame, with its duration and the time it took to make.
      var onFrame: ((RenderFrame, CAMetalLayer, Double, Duration) -> Void)?
    #endif

    var isPaused = false {
      didSet {
        link?.isPaused = isPaused
        lastTimestamp = nil
        if isPaused {
          // Lets the GPU finish before the app is suspended. An error shows at the next draw.
          try? renderer.waitUntilIdle()
        }
      }
    }

    init(session: GameSession, resources: RendererResources) throws {
      self.session = session
      self.resources = resources
      renderer = try Renderer(resources: resources)
    }

    #if DEBUG
      /// Another renderer of the same world, so that screenshots and benchmarks leave the
      /// history of the one on screen alone.
      func makeRenderer() throws -> Renderer {
        try Renderer(resources: resources)
      }
    #endif

    /// Starts drawing into `layer`, leaving any earlier one.
    func attach(_ layer: CAMetalLayer) {
      guard self.layer !== layer else { return }
      stop()
      self.layer = layer
      renderer.configure(layer)
      let link = CAMetalDisplayLink(metalLayer: layer)
      link.preferredFrameLatency = 2
      link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
      link.delegate = self
      link.isPaused = isPaused
      link.add(to: .main, forMode: .common)
      self.link = link
    }

    /// Stops drawing into `layer`, if it is the current one.
    func detach(_ layer: CAMetalLayer) {
      guard self.layer === layer else { return }
      stop()
    }

    private func stop() {
      link?.invalidate()
      link = nil
      layer = nil
      lastTimestamp = nil
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update)
    {
      let timestamp = update.targetPresentationTimestamp
      let duration = lastTimestamp.map { timestamp - $0 } ?? 0
      lastTimestamp = timestamp
      let start = ContinuousClock.now
      let frame = session.advance(deltaTime: duration)
      do {
        try renderer.draw(frame, to: update.drawable)
        budget.frameDrawn()
      } catch {
        recover(from: error)
        return
      }
      #if DEBUG
        if let layer {
          onFrame?(frame, layer, duration, ContinuousClock.now - start)
        }
      #endif
    }

    /// A GPU error stops a renderer for good, so it is replaced a few times before giving up.
    private func recover(from error: any Error) {
      Logger.game.error("draw: \(String(describing: error), privacy: .public)")
      guard budget.spend() else {
        stop()
        onFailure?()
        return
      }
      let layer = layer
      stop()
      do {
        renderer = try Renderer(resources: resources)
        if let layer {
          attach(layer)
        }
      } catch {
        Logger.game.error("rebuild: \(String(describing: error), privacy: .public)")
        onFailure?()
      }
    }
  }
#endif
