import FMCore
import Foundation
import Testing

@testable import FullMetal

/// A simulation that does what the test says.
private struct StubSimulation: Simulating {
  var snapshot = WorldSnapshot()
  var next: [GameEvent] = []
  let log: StubLog

  mutating func step(_ input: InputFrame) -> [GameEvent] {
    snapshot.tick += 1
    log.inputs.append(input)
    snapshot.enemies = log.enemies
    snapshot.player.isAirborne = log.isAirborne
    let events = log.events
    log.events = []
    return events
  }

  mutating func reset(seed: UInt64) {
    log.seeds.append(seed)
    snapshot = WorldSnapshot(epoch: snapshot.epoch + 1)
  }
}

private final class StubLog {
  var inputs: [InputFrame] = []
  var events: [GameEvent] = []
  var seeds: [UInt64] = []
  var enemies: [EnemyState] = []
  var isAirborne = false
}

@MainActor
private final class StubAudio: GameAudio {
  var isPaused = false
  var events: [GameEvent] = []

  func setPaused(_ paused: Bool) {
    isPaused = paused
  }

  func update(listener: CameraPose, events: [GameEvent]) {
    self.events += events
  }
}

@MainActor
private final class FakeInput: InputSource {
  var devices = InputDevices(hasGamepad: true)
  var onDevicesChanged: ((InputDevices) -> Void)?
  var pointerLock = PointerLock.released
  var onPointerLockChanged: ((PointerLock) -> Void)?
  var frame = InputFrame()
  var isCaptured = false
  var refusesCapture = false
  var captureRequests = 0

  func poll(deltaTime: Double) -> InputFrame {
    defer { frame = InputFrame() }
    return frame
  }

  func setPointerCaptured(_ captured: Bool) {
    isCaptured = captured
    captureRequests += 1
    set(captured ? (refusesCapture ? .unavailable : .locked) : .released)
  }

  func set(_ lock: PointerLock) {
    pointerLock = lock
    onPointerLockChanged?(lock)
  }

  func set(_ new: InputDevices) {
    devices = new
    onDevicesChanged?(new)
  }
}

@MainActor
private struct Rig {
  let input = FakeInput()
  let audio = StubAudio()
  let log = StubLog()
  let session: GameSession

  init(
    devices: InputDevices = InputDevices(hasGamepad: true),
    afterFrame: @escaping (@escaping @MainActor () -> Void) -> Void = { $0() }
  ) {
    input.devices = devices
    session = GameSession(
      input: input, simulation: StubSimulation(log: log), audio: audio, makeSeed: { 7 },
      audioTailDuration: .milliseconds(20), afterFrame: afterFrame)
  }

  var screen: AppScreen { session.state.screen }

  @discardableResult
  func run(_ input: InputFrame = InputFrame(), frames: Int = 1) -> RenderFrame {
    var last: RenderFrame?
    for _ in 0..<frames {
      self.input.frame = input
      last = session.advance(deltaTime: 1.0 / 60.0)
    }
    return last ?? session.advance(deltaTime: 0)
  }

  func start() {
    run(InputFrame(menu: [.select]))
  }

  /// Decides the match on the next tick. The end screen comes later.
  func decide(won: Bool) {
    log.events = [won ? .matchWon : .matchLost]
    run()
  }

  /// Decides the match and runs on until the end screen.
  func finish(won: Bool) {
    decide(won: won)
    for _ in 0..<GameSession.endScreenDelayTicks * 2 where screen == .playing {
      run()
    }
  }
}

@MainActor
struct GameSessionTests {
  /// `GameModel` relies on this to keep the app that hosts the tests from starting a game.
  @Test func theTestHostCanBeRecognised() {
    #expect(ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil)
  }

  private let keyboard = InputDevices(
    hasKeyboard: true, hasMouse: true, activeScheme: .keyboardMouse)

  @Test func connectingControlsShowsTheTitle() {
    let rig = Rig(devices: InputDevices())
    #expect(rig.screen == .connectInput)
    #expect(rig.audio.isPaused)
    rig.input.set(InputDevices(hasGamepad: true))
    #expect(rig.screen == .title)
  }

  @Test func startingAMatchCapturesThePointerAndSound() {
    let rig = Rig()
    #expect(!rig.input.isCaptured)
    rig.start()
    #expect(rig.screen == .playing)
    #expect(rig.log.seeds == [7])
    #expect(rig.input.isCaptured)
    #expect(!rig.audio.isPaused)
    #expect(rig.log.inputs.isEmpty)
  }

  @Test func movementKeysDoNotWorkMenusWhilePlaying() {
    let rig = Rig()
    rig.start()
    rig.run(InputFrame(move: SIMD2(0, 1), menu: [.up, .select]), frames: 3)
    #expect(rig.screen == .playing)
    #expect(rig.log.inputs.count == 3)
  }

  @Test func oneEscapePausesAndOneResumes() {
    let rig = Rig()
    rig.start()
    let escape = InputFrame(pause: true, menu: [.back])
    rig.run(escape)
    #expect(rig.screen == .paused)
    #expect(!rig.input.isCaptured)
    #expect(rig.audio.isPaused)
    rig.run(escape)
    #expect(rig.screen == .playing)
    #expect(rig.input.isCaptured)
  }

  @Test func theSimulationAndClockStopWhilePaused() {
    let rig = Rig()
    rig.start()
    rig.run(frames: 5)
    let time = rig.run(InputFrame(pause: true)).time
    let ticks = rig.session.snapshot.tick
    #expect(rig.run(frames: 30).time == time)
    #expect(rig.session.snapshot.tick == ticks)
  }

  @Test func losingTheDevicePausesAndBlocksResume() {
    let rig = Rig()
    rig.start()
    rig.input.set(InputDevices())
    #expect(rig.screen == .paused)
    rig.run()
    rig.run(InputFrame(pause: true))
    #expect(rig.screen == .paused)
    rig.input.set(InputDevices(hasGamepad: true))
    rig.run()
    rig.run(InputFrame(pause: true))
    #expect(rig.screen == .playing)
  }

  @Test func focusLossPauses() {
    let rig = Rig()
    rig.start()
    rig.session.loseFocus()
    #expect(rig.screen == .paused)
  }

  @Test func onlyALockThatWasHeldPausesWhenLost() {
    let refused = Rig(devices: keyboard)
    refused.input.refusesCapture = true
    refused.start()
    refused.run(frames: 2)
    #expect(refused.screen == .playing)

    let lost = Rig(devices: keyboard)
    lost.start()
    lost.input.set(.unavailable)
    #expect(lost.screen == .paused)
  }

  @Test func inputMadeBeforeAScreenChangeIsDropped() {
    let rig = Rig()
    rig.start()
    rig.run()
    rig.session.loseFocus()
    // Pressed while the game was still on screen.
    rig.run(InputFrame(pause: true, menu: [.select]))
    #expect(rig.screen == .paused)
  }

  @Test func clickingResumeDoesNotFireTheClick() {
    let rig = Rig()
    rig.start()
    rig.run()
    rig.run(InputFrame(pause: true))
    rig.session.perform(.resume)
    rig.run(InputFrame(firePressed: true))
    rig.run()
    #expect(!rig.log.inputs.contains { $0.firePressed })
  }

  @Test func lookAndPressesReachExactlyOneTick() {
    let rig = Rig()
    rig.start()
    rig.run()
    rig.input.frame = InputFrame(look: SIMD2(0.1, 0), firePressed: true)
    let early = rig.session.advance(deltaTime: 1.0 / 180.0)
    // Not simulated yet, but already visible.
    #expect(abs(early.camera.yaw - 0.1) < 0.0001)
    #expect(rig.log.inputs.count == 1)
    rig.input.frame = InputFrame()
    _ = rig.session.advance(deltaTime: 3.0 / 60.0)
    let used = rig.log.inputs.dropFirst()
    #expect(used.filter { $0.firePressed }.count == 1)
    #expect(used.filter { $0.look.x != 0 }.count == 1)
  }

  @Test func aLongStallRunsFewTicks() {
    let rig = Rig()
    rig.start()
    _ = rig.session.advance(deltaTime: 10)
    #expect(rig.log.inputs.count == GameSession.maximumStepsPerFrame)
  }

  @Test(arguments: [true, false])
  func matchEndShowsTheResultAndThenQuietens(won: Bool) async {
    let rig = Rig()
    rig.start()
    rig.finish(won: won)
    #expect(rig.screen == .ended(won: won))
    #expect(!rig.input.isCaptured)
    #expect(rig.audio.events.contains(won ? .matchWon : .matchLost))
    #expect(!rig.audio.isPaused)
    // No further frames are drawn.
    await rig.session.audioTail?.value
    #expect(rig.audio.isPaused)
  }

  @Test func restartingCancelsTheAudioTail() async {
    let rig = Rig()
    rig.start()
    rig.finish(won: true)
    let tail = rig.session.audioTail
    rig.run(frames: 40)
    rig.session.perform(.restart)
    await tail?.value
    #expect(rig.screen == .playing)
    #expect(!rig.audio.isPaused)
  }

  @Test func haltingDuringPlayReleasesAndSilences() {
    let rig = Rig()
    rig.start()
    rig.session.halt()
    #expect(!rig.input.isCaptured)
    #expect(rig.audio.isPaused)
    #expect(rig.input.onDevicesChanged == nil)
    let ticks = rig.log.inputs.count
    rig.run(frames: 5)
    rig.session.perform(.restart)
    rig.session.loseFocus()
    #expect(rig.log.inputs.count == ticks)
    #expect(!rig.input.isCaptured)
    #expect(rig.audio.isPaused)
  }

  @Test func haltingDuringTheAudioTailSilencesAtOnce() async {
    let rig = Rig()
    rig.start()
    rig.finish(won: false)
    #expect(!rig.audio.isPaused)
    rig.session.halt()
    #expect(rig.audio.isPaused)
    await rig.session.audioTail?.value
    #expect(rig.audio.isPaused)
  }

  @Test func aFrameDoesNotCaptureThePointerItself() {
    var deferred: [@MainActor () -> Void] = []
    let rig = Rig(afterFrame: { deferred.append($0) })
    rig.start()
    #expect(rig.screen == .playing)
    #expect(rig.input.captureRequests == 0)
    for work in deferred { work() }
    #expect(rig.input.isCaptured)
    #expect(rig.input.captureRequests == 1)
  }

  @Test func aLateCaptureDoesNothingOnceTheScreenIsLeft() {
    var deferred: [@MainActor () -> Void] = []
    let rig = Rig(afterFrame: { deferred.append($0) })
    rig.start()
    rig.session.loseFocus()
    for work in deferred { work() }
    #expect(!rig.input.isCaptured)
    #expect(rig.input.captureRequests == 0)
  }

  @Test func theEndScreenIgnoresChoicesAtFirst() {
    let rig = Rig()
    rig.start()
    rig.finish(won: true)
    rig.run(InputFrame(menu: [.select]))
    rig.session.perform(.restart)
    #expect(rig.screen == .ended(won: true))
    rig.run(frames: 40)
    rig.run(InputFrame(menu: [.select]))
    #expect(rig.screen == .playing)
    #expect(rig.log.seeds.count == 2)
    #expect(!rig.audio.isPaused)
  }

  private let dying = EnemyState(id: 1, position: .zero, activity: .dying)

  @Test(arguments: [true, false])
  func theEndScreenWaitsForTheLastBlast(won: Bool) {
    let rig = Rig()
    rig.start()
    rig.log.enemies = [dying]
    rig.decide(won: won)
    // However long the enemy takes to blow up, the match keeps running.
    rig.run(frames: 200)
    #expect(rig.screen == .playing)
    #expect(rig.log.inputs.count == 201)
    rig.log.enemies = []
    rig.run(frames: GameSession.endScreenDelayTicks - 2)
    #expect(rig.screen == .playing)
    rig.run(frames: 4)
    #expect(rig.screen == .ended(won: won))
    // It stops there, and the result is not delivered again.
    let ticks = rig.log.inputs.count
    rig.run(frames: 200)
    #expect(rig.log.inputs.count == ticks)
    #expect(rig.screen == .ended(won: won))
  }

  @Test(arguments: [true, false])
  func theEndScreenWaitsForThePlayerToLand(won: Bool) {
    let rig = Rig()
    rig.start()
    rig.log.isAirborne = true
    rig.decide(won: won)
    rig.run(frames: 200)
    #expect(rig.screen == .playing)
    // The fall can be paused like any other part of the wait.
    rig.run(InputFrame(pause: true))
    rig.run(frames: 200)
    #expect(rig.screen == .paused)
    rig.run(InputFrame(pause: true))
    rig.log.isAirborne = false
    rig.run(frames: GameSession.endScreenDelayTicks - 2)
    #expect(rig.screen == .playing)
    rig.run(frames: 4)
    #expect(rig.screen == .ended(won: won))
    let ticks = rig.log.inputs.count
    rig.run(frames: 200)
    #expect(rig.log.inputs.count == ticks)
  }

  @Test(arguments: [true, false])
  func pausingHoldsBackTheEndScreen(byFocusLoss: Bool) {
    let rig = Rig()
    rig.start()
    rig.decide(won: true)
    rig.run(frames: 20)
    if byFocusLoss {
      rig.session.loseFocus()
    } else {
      rig.run(InputFrame(pause: true))
    }
    let ticks = rig.log.inputs.count
    rig.run(frames: 200)
    #expect(rig.screen == .paused)
    #expect(rig.log.inputs.count == ticks)
    rig.run(InputFrame(pause: true))
    #expect(rig.screen == .playing)
    // Only what was left of the wait.
    rig.run(frames: GameSession.endScreenDelayTicks - 25)
    #expect(rig.screen == .playing)
    rig.run(frames: 10)
    #expect(rig.screen == .ended(won: true))
    rig.run(frames: 40)
    rig.run(InputFrame(menu: [.select]))
    #expect(rig.screen == .playing)
    // The old result is gone.
    rig.run(frames: 200)
    #expect(rig.screen == .playing)
  }

  @Test func restartingDuringTheWaitForgetsTheResult() {
    let rig = Rig()
    rig.start()
    rig.decide(won: false)
    rig.run(InputFrame(pause: true))
    rig.session.perform(.restart)
    rig.run(frames: 200)
    #expect(rig.screen == .playing)
    #expect(rig.log.seeds.count == 2)
  }

  @Test func aDecidedMatchIgnoresPlayInput() {
    let rig = Rig()
    rig.start()
    rig.decide(won: true)
    let frame = rig.run(InputFrame(look: SIMD2(0.5, 0), fireHeld: true), frames: 3)
    #expect(frame.camera.yaw == 0)
    #expect(!rig.log.inputs.contains { $0.fireHeld })
  }

  @Test func reduceMotionReachesTheRenderer() {
    let rig = Rig()
    #expect(!rig.run().settings.reducesMotion)
    rig.session.reducesMotion = true
    #expect(rig.run().settings.reducesMotion)
    rig.start()
    #expect(rig.run().settings.reducesMotion)
    rig.session.reducesMotion = false
    #expect(!rig.run().settings.reducesMotion)
  }

  @Test func quittingFromPauseReturnsToTheTitle() {
    let rig = Rig()
    rig.start()
    rig.run(InputFrame(pause: true))
    rig.run(InputFrame(menu: [.down]))
    rig.run(InputFrame(menu: [.down]))
    rig.run(InputFrame(menu: [.select]))
    #expect(rig.screen == .title)
    #expect(rig.audio.isPaused)
  }
}
