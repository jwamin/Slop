//
//  MicMonitor.swift
//  KaraOkay
//

import AVFoundation
import Observation

/// Routes the microphone to the current output (so you can hear yourself) while
/// metering it. The session mixes with other audio so Apple Music keeps playing.
@Observable
final class MicMonitor {
    // MARK: Tweakable settings

    /// Input gain in dB (-20...+24).
    var gainDB: Double = 0 {
        didSet { gainStage.globalGain = Float(gainDB) }
    }
    /// How loud the mic is in your headphones, 0...1.
    var monitorVolume: Double = 0.8 {
        didSet { applyMonitorVolume() }
    }
    /// When true the mic is metered but silent in the output.
    var isMuted = false {
        didSet { applyMonitorVolume() }
    }
    /// 80 Hz high-pass to remove handling rumble and plosives.
    var lowCutEnabled = true {
        didSet { gainStage.bands[0].bypass = !lowCutEnabled }
    }

    // Effects. These apply straight to the audio nodes, so they work whether or not
    // the engine is running; the nodes are simply bypassed or active when it starts.
    var distortion = DistortionSettings() {
        didSet { applyDistortion() }
    }
    var echo = EchoSettings() {
        didSet { applyEcho() }
    }
    var reverb = ReverbSettings() {
        didSet { applyReverb() }
    }

    // MARK: Read-only state

    private(set) var isRunning = false
    private(set) var level: Double = 0
    private(set) var peak: Double = 0
    private(set) var isClipping = false
    private(set) var routeDescription = ""
    private(set) var isHeadphoneRoute = false
    private(set) var permissionDenied = false
    private(set) var errorMessage: String?

    // MARK: Engine

    private let engine = AVAudioEngine()
    private let gainStage = AVAudioUnitEQ(numberOfBands: 1)
    private let distortionNode = AVAudioUnitDistortion()
    private let echoNode = AVAudioUnitDelay()
    private let reverbNode = AVAudioUnitReverb()
    private let monitorMixer = AVAudioMixerNode()
    // Loading a factory preset resets the unit's parameters, so only reload on change.
    private var appliedDistortionPreset: DistortionPreset?
    private var appliedReverbPreset: ReverbPreset?
    private var observers: [Task<Void, Never>] = []
    private var lastClipDate = Date.distantPast

    private nonisolated static let floorDB: Float = -60

    init() {
        let band = gainStage.bands[0]
        band.filterType = .highPass
        band.frequency = 80
        band.bypass = false
        gainStage.globalGain = 0
        monitorMixer.outputVolume = Float(monitorVolume)
        applyDistortion()
        applyEcho()
        applyReverb()
    }

    // MARK: Effects

    func isEnabled(_ kind: EffectKind) -> Bool {
        switch kind {
        case .distortion: distortion.isEnabled
        case .echo: echo.isEnabled
        case .reverb: reverb.isEnabled
        }
    }

    func toggle(_ kind: EffectKind) {
        switch kind {
        case .distortion: distortion.isEnabled.toggle()
        case .echo: echo.isEnabled.toggle()
        case .reverb: reverb.isEnabled.toggle()
        }
    }

    /// Restores an effect's parameters to their defaults, leaving it on or off as it was.
    func reset(_ kind: EffectKind) {
        switch kind {
        case .distortion: distortion = DistortionSettings(isEnabled: distortion.isEnabled)
        case .echo: echo = EchoSettings(isEnabled: echo.isEnabled)
        case .reverb: reverb = ReverbSettings(isEnabled: reverb.isEnabled)
        }
    }

    private func applyDistortion() {
        if appliedDistortionPreset != distortion.preset {
            distortionNode.loadFactoryPreset(distortion.preset.avPreset)
            appliedDistortionPreset = distortion.preset
        }
        distortionNode.preGain = Float(distortion.drive)
        distortionNode.wetDryMix = Float(distortion.mix)
        distortionNode.bypass = !distortion.isEnabled
    }

    private func applyEcho() {
        echoNode.delayTime = echo.time
        echoNode.feedback = Float(echo.feedback)
        echoNode.lowPassCutoff = Float(echo.tone)
        echoNode.wetDryMix = Float(echo.mix)
        echoNode.bypass = !echo.isEnabled
    }

    private func applyReverb() {
        if appliedReverbPreset != reverb.preset {
            reverbNode.loadFactoryPreset(reverb.preset.avPreset)
            appliedReverbPreset = reverb.preset
        }
        reverbNode.wetDryMix = Float(reverb.mix)
        reverbNode.bypass = !reverb.isEnabled
    }

    // MARK: Start / stop

    func start() async {
        guard !isRunning else { return }
        errorMessage = nil

        guard await AVAudioApplication.requestRecordPermission() else {
            permissionDenied = true
            return
        }
        permissionDenied = false

        do {
            try configureSession()
            try startEngine()
            isRunning = true
            RemoteCommandBlocker.shared.activate()
            updateRoute()  // stops again immediately if the route uses the built-in mic
            if isRunning { observeSystemEvents() }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func stop() {
        guard isRunning else { return }
        observers.forEach { $0.cancel() }
        observers.removeAll()
        gainStage.removeTap(onBus: 0)
        engine.stop()
        RemoteCommandBlocker.shared.deactivate()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isRunning = false
        level = 0
        peak = 0
        isClipping = false
    }

    private func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        // .mixWithOthers lets Apple Music (and its Sing/Karaoke mode) keep playing.
        // .allowBluetoothHFP exposes Bluetooth headset mics (e.g. AirPods) as inputs.
        try session.setCategory(
            .playAndRecord,
            mode: .default,
            options: [.mixWithOthers, .allowBluetoothA2DP, .allowBluetoothHFP]
        )

        // Never use the iPhone's own microphone: pick an external input or refuse to start.
        guard let external = session.availableInputs?.first(where: { $0.portType != .builtInMic }) else {
            throw MonitorError.noExternalMic
        }
        try session.setPreferredInput(external)
        try session.setPreferredIOBufferDuration(0.005)  // low latency monitoring
        try session.setActive(true)

        // The preference isn't binding, so confirm the route really excludes the built-in mic.
        if session.currentRoute.inputs.contains(where: { $0.portType == .builtInMic }) {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw MonitorError.noExternalMic
        }
    }

    private func startEngine() throws {
        engine.stop()
        engine.reset()

        let nodes: [AVAudioNode] = [gainStage, distortionNode, echoNode, reverbNode, monitorMixer]
        for node in nodes where node.engine == nil {
            engine.attach(node)
        }

        let inputFormat = engine.inputNode.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0 else {
            throw MonitorError.noInput
        }

        try engine.connectNode(engine.inputNode, to: gainStage, format: inputFormat)
        // gain -> distortion -> echo -> reverb -> monitor mixer (bypassed effects pass through).
        try engine.connectNode(gainStage, to: distortionNode, format: inputFormat)
        try engine.connectNode(distortionNode, to: echoNode, format: inputFormat)
        try engine.connectNode(echoNode, to: reverbNode, format: inputFormat)
        try engine.connectNode(reverbNode, to: monitorMixer, format: inputFormat)
        try engine.connectNode(monitorMixer, to: engine.mainMixerNode, format: inputFormat)

        gainStage.removeTap(onBus: 0)
        // Meter after input gain but before monitor volume/mute. The tap provider is
        // @Sendable and runs off the main actor, so it only measures and hops back to publish.
        try gainStage.installAudioTap(onBus: 0, bufferSize: 1024, format: inputFormat) { [weak self] buffer, _ in
            let (rms, samplePeak) = Self.measure(buffer)
            Task { @MainActor [weak self] in
                self?.ingest(rms: rms, peak: samplePeak)
            }
        }

        engine.prepare()
        try engine.start()
    }

    private func applyMonitorVolume() {
        monitorMixer.outputVolume = isMuted ? 0 : Float(monitorVolume)
    }

    // MARK: Metering

    /// Returns linear RMS and peak across all channels.
    private nonisolated static func measure(_ buffer: AVReadOnlyAudioPCMBuffer) -> (rms: Float, peak: Float) {
        var sumSquares: Float = 0
        var maxSample: Float = 0
        var count = 0
        for channel in 0..<Int(buffer.format.channelCount) {
            // The engine's input format is 32-bit float; ignore anything else.
            guard case .float(let samples) = buffer.channelData(channel) else { continue }
            for frame in 0..<samples.count {
                let value = abs(samples[frame])
                sumSquares += value * value
                maxSample = max(maxSample, value)
            }
            count += samples.count
        }
        guard count > 0 else { return (0, 0) }
        return ((sumSquares / Float(count)).squareRoot(), maxSample)
    }

    private nonisolated static func normalised(_ linear: Float) -> Double {
        let db = 20 * log10(max(linear, 0.000_001))
        return Double(max(0, min(1, (db - floorDB) / -floorDB)))
    }

    private func ingest(rms: Float, peak samplePeak: Float) {
        guard isRunning else { return }
        let newLevel = Self.normalised(rms)
        // Fast attack, slow release so the meter is readable.
        level = newLevel > level ? newLevel : level * 0.85 + newLevel * 0.15

        let newPeak = Self.normalised(samplePeak)
        peak = newPeak > peak ? newPeak : max(newPeak, peak - 0.01)

        if samplePeak >= 0.99 { lastClipDate = Date() }
        isClipping = Date().timeIntervalSince(lastClipDate) < 1.5
    }

    // MARK: System events

    private func observeSystemEvents() {
        let center = NotificationCenter.default
        observers = [
            Task { [weak self] in
                // Fires when an interruption (call, Siri, ...) is over and audio may resume.
                for await _ in center.notifications(named: AVAudioSession.resumptionRecommendationNotification) {
                    self?.recover()
                }
            },
            Task { [weak self] in
                for await _ in center.notifications(named: AVAudioSession.routeChangeNotification) {
                    self?.updateRoute()
                }
            },
            Task { [weak self] in
                for await _ in center.notifications(named: .AVAudioEngineConfigurationChange) {
                    self?.recover()
                }
            },
        ]
    }

    /// Re-activates the session and restarts the engine after an interruption or
    /// hardware change (e.g. headphones plugged in).
    private func recover() {
        guard isRunning else { return }
        do {
            try configureSession()
            try startEngine()
            updateRoute()
        } catch {
            // Don't leave a half-running engine behind (e.g. headset gone, no external mic).
            stop()
            errorMessage = error.localizedDescription
        }
    }

    private func updateRoute() {
        let route = AVAudioSession.sharedInstance().currentRoute
        let inputName = route.inputs.first?.portName ?? "No input"
        let outputName = route.outputs.first?.portName ?? "No output"
        routeDescription = "\(inputName) → \(outputName)"

        let headphoneTypes: Set<AVAudioSession.Port> = [
            .headphones, .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .usbAudio, .airPlay,
        ]
        isHeadphoneRoute = route.outputs.contains { headphoneTypes.contains($0.portType) }

        // E.g. the headset was unplugged and the system fell back to the iPhone mic: shut down.
        if isRunning, route.inputs.contains(where: { $0.portType == .builtInMic }) {
            stop()
            errorMessage = MonitorError.noExternalMic.localizedDescription
        }
    }
}

enum MonitorError: LocalizedError {
    case noInput
    case noExternalMic

    var errorDescription: String? {
        switch self {
        case .noInput: "No microphone input is available."
        case .noExternalMic: "Connect a headset, USB or Bluetooth microphone. \(AppName.name) never uses the iPhone's built-in microphone."
        }
    }
}
