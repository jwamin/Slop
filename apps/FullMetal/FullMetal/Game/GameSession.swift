import FMCore
import Observation

/// One run of the app's game: screens, input, the fixed-step simulation and sound.
///
/// It needs no window or GPU. Call `advance(deltaTime:)` once per displayed frame and draw
/// what it returns.
@Observable
final class GameSession {
  static let maximumStepsPerFrame = 5
  /// Seconds the end screen ignores choices, so that play input cannot dismiss it.
  static let endInputDelay = 0.5
  /// Ticks of play still shown once a match is over, no enemy is left dying and the player is
  /// on the ground, so that the last blast is seen before the end screen covers it.
  static let endScreenDelayTicks = 60
  /// How long sound keeps playing after a match, so that the closing sounds are heard.
  static let endAudioTail = Duration.seconds(1.5)

  private(set) var state: AppState
  var selection = MenuSelection()
  private(set) var hud: HUDState

  /// For unattended runs, where another app may take focus at any time.
  @ObservationIgnored var ignoresFocusLoss = false
  /// The system's Reduce Motion setting, passed on to the renderer.
  @ObservationIgnored var reducesMotion = false
  /// Set for good by `halt()`.
  @ObservationIgnored private(set) var isHalted = false
  /// Silences the game a while after a match ends, whether or not frames are still drawn.
  @ObservationIgnored private(set) var audioTail: Task<Void, Never>?
  /// The camera of the latest frame.
  @ObservationIgnored private(set) var camera: CameraPose

  @ObservationIgnored private let input: any InputSource
  @ObservationIgnored private var simulation: any Simulating
  @ObservationIgnored private let audio: any GameAudio
  @ObservationIgnored private let makeSeed: () -> UInt64
  @ObservationIgnored private let audioTailDuration: Duration
  /// Runs work once the current frame callback has returned.
  @ObservationIgnored private let afterFrame: (@escaping @MainActor () -> Void) -> Void

  @ObservationIgnored private var accumulator = FixedStepAccumulator(
    step: Conventions.tickDuration, maximumSteps: GameSession.maximumStepsPerFrame)
  @ObservationIgnored private var previous: WorldSnapshot
  /// Input not yet used by a tick.
  @ObservationIgnored private var pending = InputFrame()
  @ObservationIgnored private var events: [GameEvent] = []
  /// The screen the player saw when the current input was made.
  @ObservationIgnored private var shownScreen: AppScreen
  @ObservationIgnored private var time = 0.0
  @ObservationIgnored private var endedAge = 0.0
  /// Whether the match was won, from the tick that decides it until the end screen.
  @ObservationIgnored private var result: Bool?
  @ObservationIgnored private var ticksSinceLastBlast = 0
  @ObservationIgnored private var isCaptureRequested = false
  @ObservationIgnored private var isAudioPaused = false
  @ObservationIgnored private var isAudioTailOver = false
  @ObservationIgnored private var isAdvancing = false
  @ObservationIgnored private var pointerLock: PointerLock

  var snapshot: WorldSnapshot { simulation.snapshot }

  init(
    input: any InputSource, simulation: any Simulating, audio: any GameAudio,
    makeSeed: @escaping () -> UInt64 = { .random(in: .min ... .max) },
    audioTailDuration: Duration = GameSession.endAudioTail,
    afterFrame: @escaping (@escaping @MainActor () -> Void) -> Void = { work in Task { work() } }
  ) {
    self.input = input
    self.simulation = simulation
    self.audio = audio
    self.makeSeed = makeSeed
    self.audioTailDuration = audioTailDuration
    self.afterFrame = afterFrame
    let state = AppState(isSupported: true, devices: input.devices)
    self.state = state
    shownScreen = state.screen
    previous = simulation.snapshot
    hud = HUDState(snapshot: simulation.snapshot)
    camera = CameraPose(position: simulation.snapshot.player.eyePosition)
    pointerLock = input.pointerLock

    input.onDevicesChanged = { [weak self] devices in
      self?.send(.devicesChanged(devices))
    }
    input.onPointerLockChanged = { [weak self] lock in
      self?.pointerLockChanged(to: lock)
    }
    syncOutputs()
  }

  /// Carries out a menu button.
  func perform(_ action: MenuAction) {
    guard !isEndScreenSettling else { return }
    send(.menu(action))
  }

  /// The app or its window stopped being in front.
  func loseFocus() {
    guard !ignoresFocusLoss else { return }
    send(.focusLost)
  }

  /// Ends the session for good, when its frames can no longer be drawn: the pointer is
  /// released, sound stops and nothing advances.
  func halt() {
    guard !isHalted else { return }
    isHalted = true
    input.onDevicesChanged = nil
    input.onPointerLockChanged = nil
    audioTail?.cancel()
    syncPointerCapture()
    syncAudio()
  }

  /// Reads input, runs the ticks that are due and describes the frame to draw.
  func advance(deltaTime: Double) -> RenderFrame {
    guard !isHalted else { return makeFrame() }
    isAdvancing = true
    defer { isAdvancing = false }
    let duration = min(max(deltaTime, 0), 0.25)
    // Polled on every screen, so that nothing builds up for later.
    let polled = input.poll(deltaTime: min(duration, 0.1))
    // If the screen changed since it was shown, this input was meant for the old one.
    if state.screen == shownScreen {
      apply(polled, duration: duration)
    }
    if case .ended = state.screen {
      endedAge += duration
    }
    if state.screen != .paused {
      time += duration
    }
    shownScreen = state.screen
    syncOutputs()

    let frame = makeFrame()
    camera = frame.camera
    updateHUD(frame.snapshot)
    if !isAudioPaused {
      audio.update(listener: frame.camera, events: events)
    }
    events = []
    return frame
  }

  // MARK: - Input

  private func apply(_ polled: InputFrame, duration: Double) {
    let screen = state.screen
    switch screen {
    case .playing:
      // Menu commands are dropped: they are the same keys as movement.
      if polled.pause {
        send(.pauseRequested)
      } else {
        step(with: polled, duration: duration)
      }
    case .paused:
      // One Escape is both `pause` and `back`; resume once.
      if polled.pause {
        send(.pauseRequested)
      }
      if state.screen == screen {
        choose(polled.menu)
      }
    case .title, .ended:
      choose(polled.menu)
    case .connectInput, .unsupported:
      break
    }
  }

  private func choose(_ commands: [MenuCommand]) {
    for command in commands {
      if command == .select, isEndScreenSettling { continue }
      var next = selection
      let action = next.handle(command, on: state.screen, devices: state.devices)
      if next != selection {
        selection = next
      }
      if let action {
        perform(action)
        // The rest belonged to the screen that was just left.
        return
      }
    }
  }

  private var isEndScreenSettling: Bool {
    if case .ended = state.screen {
      return endedAge < Self.endInputDelay
    }
    return false
  }

  // MARK: - Simulation

  private func step(with polled: InputFrame, duration: Double) {
    // Nothing is left to control once the match is decided.
    if result == nil {
      pending.merge(polled)
    }
    for _ in 0..<accumulator.advance(by: duration) {
      previous = simulation.snapshot
      let happened = simulation.step(pending)
      pending.consumeTransients()
      events += happened
      if result == nil {
        if happened.contains(.matchWon) {
          decide(won: true)
        } else if happened.contains(.matchLost) {
          decide(won: false)
        }
      }
      if let won = result, isEndScreenDue() {
        result = nil
        send(.matchEnded(won: won))
        return
      }
    }
  }

  private func decide(won: Bool) {
    result = won
    ticksSinceLastBlast = 0
    pending = InputFrame()
  }

  /// Counts one tick of a decided match. Pausing stops the ticks, and so the wait.
  private func isEndScreenDue() -> Bool {
    let snapshot = simulation.snapshot
    guard !snapshot.player.isAirborne,
      !snapshot.enemies.contains(where: { $0.activity == .dying })
    else { return false }
    ticksSinceLastBlast += 1
    return ticksSinceLastBlast > Self.endScreenDelayTicks
  }

  private func startNewMatch() {
    simulation.reset(seed: makeSeed())
    previous = simulation.snapshot
    accumulator.reset()
    result = nil
    events = []
    updateHUD(simulation.snapshot)
  }

  // MARK: - State

  private func send(_ event: AppEvent) {
    guard !isHalted else { return }
    var next = state
    let effect = next.handle(event)
    let oldScreen = state.screen
    if next != state {
      state = next
    }
    if effect == .startNewMatch {
      startNewMatch()
    }
    if state.screen != oldScreen {
      audioTail?.cancel()
      switch state.screen {
      case .playing: pending = InputFrame()
      case .ended:
        endedAge = 0
        startAudioTail()
      default: break
      }
    }
    syncOutputs()
  }

  private func pointerLockChanged(to lock: PointerLock) {
    let old = pointerLock
    pointerLock = lock
    // A refusal that never locked must not pause, or play could not resume.
    if old == .locked, lock == .unavailable {
      send(.pointerLockLost)
    }
  }

  /// Makes pointer capture and sound agree with the screen.
  private func syncOutputs() {
    if isAdvancing {
      // Capturing moves the cursor, and on iPad may replace the root view controller.
      if wantsPointerCapture != isCaptureRequested {
        afterFrame { [weak self] in
          self?.syncPointerCapture()
        }
      }
    } else {
      syncPointerCapture()
    }
    syncAudio()
  }

  private var wantsPointerCapture: Bool {
    state.screen == .playing && !isHalted
  }

  /// Reads the screen when it runs, so a late call cannot capture for a screen since left.
  private func syncPointerCapture() {
    let isWanted = wantsPointerCapture
    guard isWanted != isCaptureRequested else { return }
    isCaptureRequested = isWanted
    input.setPointerCaptured(isWanted)
  }

  private func syncAudio() {
    var isAudible = state.screen == .playing
    if case .ended = state.screen {
      isAudible = !isAudioTailOver
    }
    isAudible = isAudible && !isHalted
    if isAudible == isAudioPaused {
      isAudioPaused = !isAudible
      audio.setPaused(isAudioPaused)
    }
  }

  private func startAudioTail() {
    isAudioTailOver = false
    audioTail = Task { [weak self, audioTailDuration] in
      try? await Task.sleep(for: audioTailDuration)
      guard !Task.isCancelled, let self else { return }
      isAudioTailOver = true
      syncAudio()
    }
  }

  // MARK: - Presentation

  private func makeFrame() -> RenderFrame {
    let latest = simulation.snapshot
    var shown = latest.interpolated(from: previous, alpha: accumulator.alpha)
    // Looking does not wait for the next tick.
    let (yaw, pitch) = Look.applying(
      pending.look, yaw: latest.player.yaw, pitch: latest.player.pitch)
    shown.player.yaw = yaw
    shown.player.pitch = pitch
    let pose = CameraPose(position: shown.player.eyePosition, yaw: yaw, pitch: pitch)
    return RenderFrame(
      snapshot: shown, camera: pose, time: time,
      settings: RenderSettings(reducesMotion: reducesMotion))
  }

  private func updateHUD(_ snapshot: WorldSnapshot) {
    var new = HUDState(snapshot: snapshot)
    // Ages that no longer show are pinned, so the interface is not redrawn for them.
    if new.secondsSinceHit >= Motion.hitMarker {
      new.secondsSinceHit = Conventions.neverAge
    }
    if new.secondsSinceDamaged >= Motion.damage {
      new.secondsSinceDamaged = Conventions.neverAge
      new.damageAngle = 0
    }
    if new != hud {
      hud = new
    }
  }
}
