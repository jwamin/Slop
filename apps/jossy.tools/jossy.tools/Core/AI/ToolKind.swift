//
//  ToolKind.swift
//  jossy.tools
//

import SwiftUI

/// Every tool in the app. The raw value is stored in `HistoryEntry.tool`, so don't rename cases.
nonisolated enum ToolKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case breakdown
    case toneRewriter
    case toneReader
    case brainDump
    case estimate
    case explainer

    var id: String { rawValue }

    var name: String {
        switch self {
        case .breakdown: "Breakdown"
        case .toneRewriter: "Tone Rewriter"
        case .toneReader: "Tone Reader"
        case .brainDump: "Brain Dump"
        case .estimate: "Time Estimate"
        case .explainer: "Explainer"
        }
    }

    var summary: String {
        switch self {
        case .breakdown: "Split a task into doable steps."
        case .toneRewriter: "Say it more kindly, formally or simply."
        case .toneReader: "How does this message come across?"
        case .brainDump: "Turn a ramble into a task list."
        case .estimate: "How long will this really take?"
        case .explainer: "Explain anything, at your level."
        }
    }

    var systemImage: String {
        switch self {
        case .breakdown: "list.bullet.indent"
        case .toneRewriter: "wand.and.sparkles"
        case .toneReader: "eyeglasses"
        case .brainDump: "brain.head.profile"
        case .estimate: "timer"
        case .explainer: "lightbulb"
        }
    }

    /// The tool's secondary colour (SPEC §3). Placeholder system colours until M5.
    var tint: Color {
        switch self {
        case .breakdown: .orange
        case .toneRewriter: .purple
        case .toneReader: .pink
        case .brainDump: .indigo
        case .estimate: .green
        case .explainer: .yellow
        }
    }

    var isMVP: Bool {
        switch self {
        case .breakdown, .toneRewriter, .toneReader: true
        case .brainDump, .estimate, .explainer: false
        }
    }
}

/// Which engine produced a result. Raw value is stored in `HistoryEntry.engine`.
nonisolated enum EngineKind: String, Codable, Sendable {
    case onDevice
    case claude

    var label: String {
        switch self {
        case .onDevice: "On-device"
        case .claude: "Claude"
        }
    }
}
