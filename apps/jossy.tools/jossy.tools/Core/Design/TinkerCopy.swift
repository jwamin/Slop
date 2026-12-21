//
//  TinkerCopy.swift
//  jossy.tools
//
//  All of Tinker's copy lives here. Every playful line has a plain calm-mode alternative.
//

import Foundation

nonisolated struct TinkerLine: Sendable, Equatable {
    let playful: String
    let calm: String

    func text(calm calmMode: Bool) -> String {
        calmMode ? calm : playful
    }
}

nonisolated enum TinkerCopy {
    static let loadingLines: [TinkerLine] = [
        TinkerLine(playful: "Rummaging through the bins…", calm: "Working…"),
        TinkerLine(playful: "Untangling the string…", calm: "Working…"),
        TinkerLine(playful: "Sharpening a very small pencil…", calm: "Working…"),
        TinkerLine(playful: "Consulting the snack-based oracle…", calm: "Working…"),
    ]

    static func randomLoadingLine(calm: Bool) -> String {
        (loadingLines.randomElement() ?? loadingLines[0]).text(calm: calm)
    }

    static let homeGreeting = TinkerLine(
        playful: "What are we untangling today?",
        calm: "Choose a tool."
    )

    static let continueHeading = TinkerLine(
        playful: "Pick up where you left off",
        calm: "Continue"
    )

    static let comingSoon = TinkerLine(
        playful: "Tinker is still building this one. Check back soon!",
        calm: "This tool isn't available yet."
    )

    static let historyEmpty = TinkerLine(
        playful: "Nothing here yet. Tinker's bins are empty!",
        calm: "No history yet."
    )

    static let apiKeyMissing = TinkerLine(
        playful: "No Claude key yet, so Tinker will stick to on-device thinking.",
        calm: "No API key set. On-device AI only."
    )

    static let apiKeySaved = TinkerLine(
        playful: "Key tucked safely into the Keychain.",
        calm: "API key saved."
    )

    static let saveFailed = TinkerLine(
        playful: "Tinker dropped that one. Try again?",
        calm: "Couldn't save. Try again."
    )
}
