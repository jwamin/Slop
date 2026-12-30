import FMAssets
import FMAudio
import FMCore
import FMRender
import FMSim
import Metal
import OSLog
import Observation

/// Builds the game once and owns it for the life of the app.
@Observable
final class GameModel {
  enum Status {
    case loading
    case unsupported
    case ready(GameSession)
  }

  private(set) var status = Status.loading
  #if !targetEnvironment(simulator)
    @ObservationIgnored private(set) var renderLoop: RenderLoop?
  #endif
  @ObservationIgnored private var isLoading = false
  @ObservationIgnored private var isActive = true
  @ObservationIgnored private(set) var isVisible = true
  @ObservationIgnored private(set) var reducesMotion = false

  func load() async {
    // A test bundle hosted in the app must not start a game.
    guard !isLoading, ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil
    else { return }
    isLoading = true
    #if targetEnvironment(simulator)
      status = .unsupported
    #else
      guard let device = MTLCreateSystemDefaultDevice(),
        RenderCapabilities(device: device).tier != .unsupported,
        let library = device.makeDefaultLibrary()
      else {
        status = .unsupported
        return
      }
      #if DEBUG && os(macOS)
        let autoplay = Autoplay(arguments: ProcessInfo.processInfo.arguments)
        let input: any InputSource = autoplay?.input ?? PlatformInput.makeInputSource()
      #else
        let input: any InputSource = PlatformInput.makeInputSource()
      #endif

      let (world, simulation) = await Self.makeWorld()
      #if DEBUG
        // `-FMMute` never touches the audio system, which can block while it starts.
        let isMuted = ProcessInfo.processInfo.arguments.contains("-FMMute")
        var audio: any GameAudio = isMuted ? SilentAudio() : SynthGameAudio(level: world.level)
      #else
        let audio: any GameAudio = SynthGameAudio(level: world.level)
      #endif
      #if DEBUG && os(macOS)
        if let autoplay {
          audio = autoplay.listen(to: audio)
        }
      #endif
      do {
        let resources = RendererResources(device: device, library: library, world: world)
        let session = GameSession(input: input, simulation: simulation, audio: audio)
        let loop = try RenderLoop(session: session, resources: resources)
        loop.onFailure = { [weak self] in
          self?.renderingFailed()
        }
        session.reducesMotion = reducesMotion
        #if DEBUG && os(macOS)
          autoplay?.attach(session: session, loop: loop)
        #endif
        if !isActive {
          session.loseFocus()
        }
        loop.isPaused = isDrawingPaused
        renderLoop = loop
        status = .ready(session)
      } catch {
        Logger.game.error("renderer: \(String(describing: error), privacy: .public)")
        status = .unsupported
      }
    #endif
  }

  /// Drawing has stopped for good.
  func renderingFailed() {
    if case .ready(let session) = status {
      session.halt()
    }
    status = .unsupported
  }

  func loseFocus() {
    if case .ready(let session) = status {
      session.loseFocus()
    }
  }

  /// Follows the system's Reduce Motion setting.
  func setReducesMotion(_ reducesMotion: Bool) {
    self.reducesMotion = reducesMotion
    if case .ready(let session) = status {
      session.reducesMotion = reducesMotion
    }
  }

  /// Follows the scene: pauses when not in front, and stops drawing when not on screen.
  func setActive(_ active: Bool, isVisible: Bool) {
    isActive = active
    self.isVisible = isVisible
    if !active {
      loseFocus()
    }
    #if !targetEnvironment(simulator)
      renderLoop?.isPaused = isDrawingPaused
    #endif
  }

  /// GPU work from the background is an error, and a GPU error is permanent. The Mac has no
  /// such rule, and its scene phase does not follow the window.
  var isDrawingPaused: Bool {
    #if os(macOS)
      false
    #else
      !isVisible
    #endif
  }

  /// Off the main thread: the world and the navigation grid take seconds in Debug builds.
  @concurrent
  private nonisolated static func makeWorld() async -> (WorldData, Simulation) {
    let world = WorldGenerator.makeWorld()
    return (world, Simulation(level: world.level, seed: WorldGenerator.defaultSeed))
  }
}

#if DEBUG
  private final class SilentAudio: GameAudio {
    func setPaused(_ paused: Bool) {}
    func update(listener: CameraPose, events: [GameEvent]) {}
  }
#endif

extension Logger {
  nonisolated static let game = Logger(subsystem: "FullMetal", category: "game")
}
