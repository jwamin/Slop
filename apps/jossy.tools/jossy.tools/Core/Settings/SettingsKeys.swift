//
//  SettingsKeys.swift
//  jossy.tools
//
//  UserDefaults keys and defaults for SPEC §9. Views read these with @AppStorage.
//  TODO(M5): mirror to NSUbiquitousKeyValueStore (needs the KVS entitlement).
//

import Foundation

nonisolated enum SettingsKey {
    static let claudeModel = "ai.claudeModel"
    static let enginePreference = "ai.enginePreference"
    static let allowClaudeOnCellular = "ai.allowCellular"
    static let calmMode = "personality.calmMode"
    static let sounds = "personality.sounds"
    static let haptics = "personality.haptics"
    static let confetti = "personality.confetti"
    static let defaultSpiceLevel = "breakdown.defaultSpice"
    static let pace = "estimate.pace"
    static let historyRetentionDays = "history.retentionDays"
    static let dyslexiaFont = "accessibility.dyslexiaFont"
    static let stepTextScale = "accessibility.stepTextScale"
}

nonisolated enum EnginePreference: String, CaseIterable, Identifiable, Sendable {
    case automatic, preferOnDevice, preferClaude

    var id: String { rawValue }

    var label: String {
        switch self {
        case .automatic: "Automatic"
        case .preferOnDevice: "Prefer on-device"
        case .preferClaude: "Prefer Claude"
        }
    }
}

nonisolated enum Pace: String, CaseIterable, Identifiable, Sendable {
    case quick, average, slower

    var id: String { rawValue }

    var label: String {
        switch self {
        case .quick: "I'm usually quick"
        case .average: "Average"
        case .slower: "Things take me longer"
        }
    }
}

nonisolated enum SettingsDefault {
    static let claudeModel = ClaudeModel.default
    static let enginePreference = EnginePreference.automatic
    static let allowClaudeOnCellular = true
    static let calmMode = false
    static let sounds = true
    static let haptics = true
    static let confetti = true
    static let defaultSpiceLevel = 3
    static let pace = Pace.average
    static let historyRetentionDays = 90
    static let dyslexiaFont = false
    static let stepTextScale = 1.0
}
