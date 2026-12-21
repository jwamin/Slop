//
//  AppConfig.swift
//  jossy.tools
//
//  The single place for Claude model IDs (and, from M1, the API version and
//  endpoint). Never hard-code a dated model ID anywhere else.
//

import Foundation

nonisolated enum ClaudeModel: String, CaseIterable, Identifiable, Sendable {
    case opus = "claude-opus-5-5"
    case haiku = "claude-haiku-5-5"

    static let `default`: ClaudeModel = .opus

    var id: String { rawValue }

    var label: String {
        switch self {
        case .opus: "Opus (best)"
        case .haiku: "Haiku (cheaper)"
        }
    }
}

nonisolated enum AppConfig {
    static let bundleID = "com.jossy.jossy-tools"
    static let keychainService = "com.jossy.jossy-tools.claude"
    static let keychainAPIKeyAccount = "anthropic-api-key"
    // M1: add the Messages endpoint and `anthropic-version` here after checking the current API docs.
}
