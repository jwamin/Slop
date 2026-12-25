import AVFAudio
import FMCore
import simd

/// The game's sound: synthesised one-shots and looping surf, spatialised with AVAudioEngine.
///
/// Weapon, reload, death and announcement sounds play centred; the rest are placed in the
/// world. If the audio output cannot start, the game stays silent and it is retried later.
/// On iOS this configures the shared audio session as ambient.
@MainActor
public final class SynthGameAudio: GameAudio {
  static let worldVoiceCount = 16
  static let flatVoiceCount = 6
  static let surfVoiceCount = 4

  private let engine = AVAudioEngine()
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
  /// The index in `surfPoints` each surf player is looping at.
  private(set) var surfAssignments = [Int?](repeating: nil, count: surfVoiceCount)

  /// False if the engine refused a connection, which leaves the game silent.
  private var isGraphBuilt = false
  private var isPaused = false
  private let clock = ContinuousClock()
  private let launch: ContinuousClock.Instant
  private var pauseStart: ContinuousClock.Instant?
  private var pausedTotal = Duration.zero
  private var nextStartAttempt = 0.0

  /// Creates the sounds and starts the audio output.
  ///
  /// - Parameter level: The level whose `surfPoints` carry the sound of the sea.
  public convenience init(level: LevelData) {
    self.init(level: level, engineSetup: { _ in })
  }

  /// `engineSetup` runs before the graph is built, so tests can select offline rendering.
  init(level: LevelData, engineSetup: (AVAudioEngine) throws -> Void) rethrows {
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
      let offset = surf.count * voice / Self.surfVoiceCount
      return Self.buffer(Array(surf[offset...] + surf[..<offset]), format: format)
    }
    worldPlayers = (0..<Self.worldVoiceCount).map { _ in AVAudioPlayerNode() }
    flatPlayers = (0..<Self.flatVoiceCount).map { _ in AVAudioPlayerNode() }
    surfPlayers = (0..<Self.surfVoiceCount).map { _ in AVAudioPlayerNode() }
    try engineSetup(engine)
    do {
      try buildGraph()
      isGraphBuilt = true
    } catch {
      isGraphBuilt = false
    }
    startIfNeeded()
  }

  // MARK: - GameAudio

  public func setPaused(_ paused: Bool) {
    guard paused != isPaused else { return }
    isPaused = paused
    if paused {
      pauseStart = clock.now
      for player in allPlayers {
        player.pause()
      }
    } else {
      if let pauseStart {
        pausedTotal += clock.now - pauseStart
      }
      pauseStart = nil
      if engine.isRunning {
        for player in allPlayers {
          try? player.playAudio()
        }
      } else {
        startIfNeeded()
      }
    }
  }

  public func update(listener: CameraPose, events: [GameEvent]) {
    guard !isPaused else { return }
    startIfNeeded()
    guard engine.isRunning else { return }
    moveListener(to: listener)
    updateSurf(listener: listener.position)
    for event in events {
      play(SoundCue(event))
    }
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
  }

  private func moveListener(to pose: CameraPose) {
    let forward = Look.forward(yaw: pose.yaw, pitch: pose.pitch)
    let up = simd_cross(Look.right(yaw: pose.yaw), forward)
    environment.listenerPosition = Self.point(pose.position)
    environment.listenerVectorOrientation = AVAudio3DVectorOrientation(
      forward: Self.point(forward), up: Self.point(up))
  }

  /// Loops surf at the points nearest the listener, leaving voices already there untouched.
  private func updateSurf(listener: SIMD3<Float>) {
    let nearest = surfPoints.indices
      .sorted {
        simd_distance_squared(surfPoints[$0], listener)
          < simd_distance_squared(surfPoints[$1], listener)
      }
      .prefix(Self.surfVoiceCount)
    var waiting = nearest.filter { !surfAssignments.contains($0) }
    for voice in surfAssignments.indices {
      if let point = surfAssignments[voice], nearest.contains(point) { continue }
      guard !waiting.isEmpty else { continue }
      let point = waiting.removeFirst()
      let player = surfPlayers[voice]
      player.stop()
      player.position = Self.point(surfPoints[point])
      player.scheduleBuffer(surfBuffers[voice], at: nil, options: .loops, completionHandler: nil)
      // A voice that did not start stays unassigned, so the next frame retries it.
      let started: Void? = try? player.playAudio()
      surfAssignments[voice] = started == nil ? nil : point
    }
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
    for player in surfPlayers {
      player.volume = 0.6
    }
  }

  /// Starts the engine at launch, and again after an interruption or output change stops it.
  private func startIfNeeded() {
    guard isGraphBuilt, !engine.isRunning, currentTime >= nextStartAttempt else { return }
    do {
      try activateSession()
      try engine.start()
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
    for player in worldPlayers + flatPlayers {
      try? player.playAudio()
    }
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
