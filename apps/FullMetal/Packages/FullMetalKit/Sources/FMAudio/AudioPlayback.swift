import AVFAudio
import FMCore
import simd

/// The AVAudioEngine graph and everything that plays through it.
///
/// Every call here can block inside CoreAudio, so only `AudioRenderer` owns one, off the main
/// thread.
final class AudioPlayback {
  static let worldVoiceCount = 16
  static let flatVoiceCount = 6
  static let surfVoiceCount = 4
  /// A surf voice moves only to a point nearer than this fraction of its current distance.
  private static let surfSwitchRatio: Float = 0.85
  private static let surfFadeDuration = 0.25
  private static let surfVolume: Float = 0.6

  let engine = AVAudioEngine()
  private let environment = AVAudioEnvironmentNode()
  private let bus = AVAudioMixerNode()
  private let limiter = AVAudioUnitEffect(
    audioComponentDescription: AudioComponentDescription(
      componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
      componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0,
      componentFlagsMask: 0))

  private let buffers: [SoundKind: AVAudioPCMBuffer]
  private let surfBuffers: [AVAudioPCMBuffer]
  private let surfPoints: [SIMD3<Float>]

  private let worldPlayers: [AVAudioPlayerNode]
  private let flatPlayers: [AVAudioPlayerNode]
  private let surfPlayers: [AVAudioPlayerNode]
  private(set) var worldVoices = VoicePool(count: worldVoiceCount)
  private(set) var flatVoices = VoicePool(count: flatVoiceCount)
  /// The index in `surfPoints` each surf voice belongs at.
  private(set) var surfAssignments = [Int?](repeating: nil, count: surfVoiceCount)
  /// The point each surf player is looping at; it trails the assignment while fading out.
  private var surfSounding = [Int?](repeating: nil, count: surfVoiceCount)
  private var surfGains = [Float](repeating: 0, count: surfVoiceCount)
  private var lastSurfTime = 0.0
  /// True while the engine is paused by `setPaused`, so its schedules are still wanted.
  private var isEnginePaused = false

  /// False if the engine refused a connection, which leaves the game silent.
  private(set) var isGraphBuilt = false
  private var isPaused = false
  private let clock = ContinuousClock()
  private let launch: ContinuousClock.Instant
  private var pauseStart: ContinuousClock.Instant?
  private var pausedTotal = Duration.zero
  private var nextStartAttempt = 0.0
  private let engineStart: @Sendable (AVAudioEngine) throws -> Void
  /// Events waiting for the output to be able to play them.
  private var waiting: [TimedEvent] = []

  /// Synthesises the sounds, builds the graph and starts the engine.
  ///
  /// `engineSetup` runs before the graph is built, so tests can select offline rendering. If it
  /// throws, nothing is built or started.
  init(
    level: LevelData,
    engineSetup: @Sendable (AVAudioEngine) throws -> Void,
    engineStart: @escaping @Sendable (AVAudioEngine) throws -> Void
  ) {
    self.engineStart = engineStart
    launch = clock.now
    surfPoints = level.surfPoints
    let format = Self.format(channels: 1)
    var buffers: [SoundKind: AVAudioPCMBuffer] = [:]
    for kind in SoundKind.allCases where kind != .surf {
      buffers[kind] = Self.buffer(SoundSynthesizer.samples(for: kind), format: format)
    }
    self.buffers = buffers
    // Rotating the loop keeps neighbouring emitters from swelling in step.
    let surf = SoundSynthesizer.samples(for: .surf)
    surfBuffers = (0..<Self.surfVoiceCount).compactMap { voice in
      // The loop holds two swells, so the offsets spread over half of it.
      let offset = surf.count * voice / (2 * Self.surfVoiceCount)
      return Self.buffer(Array(surf[offset...] + surf[..<offset]), format: format)
    }
    worldPlayers = (0..<Self.worldVoiceCount).map { _ in AVAudioPlayerNode() }
    flatPlayers = (0..<Self.flatVoiceCount).map { _ in AVAudioPlayerNode() }
    surfPlayers = (0..<Self.surfVoiceCount).map { _ in AVAudioPlayerNode() }
    do {
      try engineSetup(engine)
      try buildGraph()
      isGraphBuilt = true
    } catch {
      isGraphBuilt = false
    }
    startIfNeeded()
  }

  // MARK: - Commands

  func setPaused(_ paused: Bool) {
    guard paused != isPaused else { return }
    isPaused = paused
    if paused {
      pauseStart = clock.now
      for player in allPlayers {
        player.pause()
      }
      if engine.isRunning {
        engine.pause()
        isEnginePaused = true
      }
    } else {
      if let pauseStart {
        pausedTotal += clock.now - pauseStart
      }
      pauseStart = nil
      if isEnginePaused {
        isEnginePaused = false
        resumeEngine()
      } else {
        startIfNeeded()
      }
    }
  }

  /// Keeps events for the next `update` that finds the output running.
  func enqueue(_ events: [TimedEvent]) {
    waiting += events
  }

  func update(listener: CameraPose) {
    if !isPaused {
      startIfNeeded()
    }
    // Ages are judged after the start, which may have taken a long time.
    let now = clock.now
    waiting.removeAll { !$0.isWanted(at: now) }
    guard !isPaused, engine.isRunning else { return }
    moveListener(to: listener)
    assignSurf(listener: listener.position)
    updateSurf()
    for timed in waiting {
      play(SoundCue(timed.event))
    }
    waiting = []
  }

  // MARK: - Playback

  var currentTime: Double {
    if engine.isInManualRenderingMode {
      return Double(engine.manualRenderingSampleTime) / SoundSynthesizer.sampleRate
    }
    return (clock.now - launch - pausedTotal) / .seconds(1)
  }

  private var allPlayers: [AVAudioPlayerNode] {
    worldPlayers + flatPlayers + surfPlayers
  }

  private func play(_ cue: SoundCue) {
    guard let buffer = buffers[cue.kind] else { return }
    let duration = Double(buffer.frameLength) / SoundSynthesizer.sampleRate
    let player: AVAudioPlayerNode
    if let position = cue.position {
      guard
        let index = worldVoices.claim(
          priority: cue.kind.priority, duration: duration, at: currentTime)
      else { return }
      player = worldPlayers[index]
      player.position = Self.point(position)
    } else {
      guard
        let index = flatVoices.claim(
          priority: cue.kind.priority, duration: duration, at: currentTime)
      else { return }
      player = flatPlayers[index]
    }
    player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
    if !player.isPlaying {
      try? player.playAudio()
    }
  }

  private func moveListener(to pose: CameraPose) {
    let forward = Look.forward(yaw: pose.yaw, pitch: pose.pitch)
    let up = simd_cross(Look.right(yaw: pose.yaw), forward)
    environment.listenerPosition = Self.point(pose.position)
    environment.listenerVectorOrientation = AVAudio3DVectorOrientation(
      forward: Self.point(forward), up: Self.point(up))
  }

  // MARK: - Surf

  /// Gives the voices the points nearest the listener, keeping each where it is unless another
  /// point is clearly nearer.
  private func assignSurf(listener: SIMD3<Float>) {
    func distance(_ point: Int) -> Float {
      simd_distance(surfPoints[point], listener)
    }
    var unused = surfPoints.indices
      .filter { !surfAssignments.contains($0) }
      .sorted { distance($0) < distance($1) }
    for voice in surfAssignments.indices where surfAssignments[voice] == nil && !unused.isEmpty {
      surfAssignments[voice] = unused.removeFirst()
    }
    while let nearest = unused.first {
      let farthest = surfAssignments.enumerated()
        .compactMap { voice, point in point.map { (voice: voice, distance: distance($0)) } }
        .max { $0.distance < $1.distance }
      guard let farthest, distance(nearest) < farthest.distance * Self.surfSwitchRatio else {
        break
      }
      surfAssignments[farthest.voice] = unused.removeFirst()
    }
  }

  /// Starts idle voices, and fades a reassigned one out before moving it and fading it back in.
  private func updateSurf() {
    let now = currentTime
    let step = Float(min(max(now - lastSurfTime, 0), 0.1) / Self.surfFadeDuration)
    lastSurfTime = now
    for voice in surfAssignments.indices {
      guard let target = surfAssignments[voice] else { continue }
      if surfSounding[voice] == nil {
        startSurf(voice, at: target, gain: 1)
      } else if surfSounding[voice] == target {
        setSurfGain(min(surfGains[voice] + step, 1), voice: voice)
      } else if surfGains[voice] > step {
        setSurfGain(surfGains[voice] - step, voice: voice)
      } else {
        startSurf(voice, at: target, gain: 0)
      }
    }
  }

  /// A voice that fails to start is left silent and retried by the next update.
  private func startSurf(_ voice: Int, at point: Int, gain: Float) {
    let player = surfPlayers[voice]
    player.stop()
    player.position = Self.point(surfPoints[point])
    setSurfGain(gain, voice: voice)
    player.scheduleBuffer(surfBuffers[voice], at: nil, options: .loops, completionHandler: nil)
    let started: Void? = try? player.playAudio()
    surfSounding[voice] = started == nil ? nil : point
  }

  private func setSurfGain(_ gain: Float, voice: Int) {
    surfGains[voice] = gain
    surfPlayers[voice].volume = Self.surfVolume * gain
  }

  // MARK: - Engine

  private func buildGraph() throws {
    let mono = Self.format(channels: 1)
    let stereo = Self.format(channels: 2)
    for node in [environment, bus, limiter] + allPlayers {
      engine.attach(node)
    }
    for player in worldPlayers + surfPlayers {
      try engine.connectNode(player, to: environment, format: mono)
      player.renderingAlgorithm = .auto
    }
    for player in flatPlayers {
      try engine.connectNode(player, to: bus, format: mono)
    }
    try engine.connectNode(environment, to: bus, format: stereo)
    try engine.connectNode(bus, to: limiter, format: stereo)
    try engine.connectNode(limiter, to: engine.mainMixerNode, format: stereo)

    let attenuation = environment.distanceAttenuationParameters
    attenuation.distanceAttenuationModel = .inverse
    attenuation.referenceDistance = 4
    attenuation.maximumDistance = 80
    // Headroom for overlapping voices; the limiter catches the rest.
    bus.outputVolume = 0.6
  }

  /// Starts the engine at launch, and again after an interruption or output change stops it.
  private func startIfNeeded() {
    guard isGraphBuilt, !engine.isRunning, currentTime >= nextStartAttempt else { return }
    do {
      try startEngine()
    } catch {
      nextStartAttempt = currentTime + 1
      return
    }
    // A stopped engine loses what was scheduled.
    for player in allPlayers {
      player.stop()
    }
    worldVoices.releaseAll()
    flatVoices.releaseAll()
    surfAssignments = surfAssignments.map { _ in nil }
    surfSounding = surfSounding.map { _ in nil }
    for player in worldPlayers + flatPlayers {
      try? player.playAudio()
    }
  }

  /// Continues after `setPaused`. One-shots carry on where they paused. Surf is scheduled
  /// again, in case the system dropped it while the engine was paused.
  private func resumeEngine() {
    do {
      try startEngine()
    } catch {
      // The next update finds the engine stopped and restarts it from scratch.
      return
    }
    for player in worldPlayers + flatPlayers {
      try? player.playAudio()
    }
    for voice in surfSounding.indices {
      if let point = surfSounding[voice] {
        startSurf(voice, at: point, gain: surfGains[voice])
      }
    }
  }

  private func startEngine() throws {
    try activateSession()
    try engineStart(engine)
  }

  private func activateSession() throws {
    #if os(iOS)
      guard !engine.isInManualRenderingMode else { return }
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.ambient)
      try session.setActive(true)
    #endif
  }

  // MARK: - Conversions

  private static func format(channels: AVAudioChannelCount) -> AVAudioFormat {
    // The initialiser only fails for unsupported layouts; mono and stereo are supported.
    AVAudioFormat(
      standardFormatWithSampleRate: SoundSynthesizer.sampleRate, channels: channels)!
  }

  private static func buffer(_ samples: [Float], format: AVAudioFormat) -> AVAudioPCMBuffer? {
    let length = AVAudioFrameCount(samples.count)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: length),
      let channel = buffer.floatChannelData?[0]
    else { return nil }
    samples.withUnsafeBufferPointer { source in
      if let base = source.baseAddress {
        channel.update(from: base, count: source.count)
      }
    }
    buffer.frameLength = length
    return buffer
  }

  private static func point(_ value: SIMD3<Float>) -> AVAudio3DPoint {
    AVAudio3DPoint(x: value.x, y: value.y, z: value.z)
  }
}
