//
//  EffectSettings.swift
//  KaraOkay
//

import AVFoundation

/// The three vocal effects. Order is the signal-chain order.
enum EffectKind: String, CaseIterable, Identifiable {
    case distortion, echo, reverb

    var id: String { rawValue }

    var title: String {
        switch self {
        case .distortion: "Distortion"
        case .echo: "Echo"
        case .reverb: "Reverb"
        }
    }

    var systemImage: String {
        switch self {
        case .distortion: AppGlyph.distortion
        case .echo: AppGlyph.echo
        case .reverb: AppGlyph.reverb
        }
    }
}

// MARK: - Distortion

enum DistortionPreset: String, CaseIterable, Identifiable {
    case overdrive, fuzz, radio, brokenSpeaker, loFi

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overdrive: "Overdrive"
        case .fuzz: "Fuzz"
        case .radio: "Radio"
        case .brokenSpeaker: "Broken Speaker"
        case .loFi: "Lo-Fi"
        }
    }

    var avPreset: AVAudioUnitDistortionPreset {
        switch self {
        case .overdrive: .multiDistortedCubed
        case .fuzz: .multiDistortedFunk
        case .radio: .speechRadioTower
        case .brokenSpeaker: .multiBrokenSpeaker
        case .loFi: .drumsLoFi
        }
    }
}

struct DistortionSettings: Equatable {
    static let driveRange = -20.0...20.0   // dB of pre-gain into the distortion
    static let mixRange = 0.0...100.0      // % wet

    var isEnabled = false
    var preset: DistortionPreset = .overdrive
    var drive = 0.0
    var mix = 25.0
}

// MARK: - Echo

struct EchoSettings: Equatable {
    static let timeRange = 0.05...1.0       // seconds
    static let feedbackRange = 0.0...80.0   // % (capped so it can't run away)
    static let toneRange = 1_000.0...16_000.0  // low-pass cutoff in Hz, darker repeats when low
    static let mixRange = 0.0...100.0

    var isEnabled = false
    var time = 0.28
    var feedback = 30.0
    var tone = 6_000.0
    var mix = 20.0
}

// MARK: - Reverb

enum ReverbPreset: String, CaseIterable, Identifiable {
    case smallRoom, mediumRoom, largeRoom, mediumHall, largeHall, plate, cathedral

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smallRoom: "Small Room"
        case .mediumRoom: "Medium Room"
        case .largeRoom: "Large Room"
        case .mediumHall: "Medium Hall"
        case .largeHall: "Large Hall"
        case .plate: "Plate"
        case .cathedral: "Cathedral"
        }
    }

    var avPreset: AVAudioUnitReverbPreset {
        switch self {
        case .smallRoom: .smallRoom
        case .mediumRoom: .mediumRoom
        case .largeRoom: .largeRoom
        case .mediumHall: .mediumHall
        case .largeHall: .largeHall
        case .plate: .plate
        case .cathedral: .cathedral
        }
    }
}

struct ReverbSettings: Equatable {
    static let mixRange = 0.0...100.0

    var isEnabled = false
    var preset: ReverbPreset = .mediumHall
    var mix = 25.0
}
