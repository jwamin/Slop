//
//  SettingsView.swift
//  jossy.tools
//
//  SPEC §9. Plain values live in UserDefaults; the API key lives only in the Keychain.
//

import FoundationModels
import SwiftUI

struct SettingsView: View {
    @Environment(PersistenceController.self) private var persistence

    @AppStorage(SettingsKey.claudeModel) private var claudeModel = SettingsDefault.claudeModel
    @AppStorage(SettingsKey.enginePreference) private var enginePreference = SettingsDefault.enginePreference
    @AppStorage(SettingsKey.allowClaudeOnCellular) private var allowCellular = SettingsDefault.allowClaudeOnCellular
    @AppStorage(SettingsKey.calmMode) private var calmMode = SettingsDefault.calmMode
    @AppStorage(SettingsKey.sounds) private var sounds = SettingsDefault.sounds
    @AppStorage(SettingsKey.haptics) private var haptics = SettingsDefault.haptics
    @AppStorage(SettingsKey.confetti) private var confetti = SettingsDefault.confetti
    @AppStorage(SettingsKey.defaultSpiceLevel) private var spiceLevel = SettingsDefault.defaultSpiceLevel
    @AppStorage(SettingsKey.pace) private var pace = SettingsDefault.pace
    @AppStorage(SettingsKey.historyRetentionDays) private var retentionDays = SettingsDefault.historyRetentionDays
    @AppStorage(SettingsKey.dyslexiaFont) private var dyslexiaFont = SettingsDefault.dyslexiaFont
    @AppStorage(SettingsKey.stepTextScale) private var stepTextScale = SettingsDefault.stepTextScale

    @State private var confirmClearHistory = false

    var body: some View {
        Form {
            Section {
                APIKeyRow(calmMode: calmMode)
                Picker("Claude model", selection: $claudeModel) {
                    ForEach(ClaudeModel.allCases) { Text($0.label).tag($0) }
                }
                Picker("Engine", selection: $enginePreference) {
                    ForEach(EnginePreference.allCases) { Text($0.label).tag($0) }
                }
                #if os(iOS)
                Toggle("Allow Claude on cellular", isOn: $allowCellular)
                #endif
            } header: {
                Text("AI")
            }

            Section("Personality") {
                Toggle("Calm mode", isOn: $calmMode)
                Toggle("Sounds", isOn: $sounds).disabled(calmMode)
                Toggle("Haptics", isOn: $haptics)
                Toggle("Confetti", isOn: $confetti).disabled(calmMode)
            }

            Section("Breakdown") {
                Stepper(value: $spiceLevel, in: 1...5) {
                    LabeledContent("Default spice level") {
                        SpiceLevelLabel(level: spiceLevel)
                    }
                }
            }

            Section("Estimate") {
                Picker("My pace", selection: $pace) {
                    ForEach(Pace.allCases) { Text($0.label).tag($0) }
                }
            }

            Section("History") {
                Picker("Keep history for", selection: $retentionDays) {
                    Text("30 days").tag(30)
                    Text("90 days").tag(90)
                    Text("1 year").tag(365)
                    Text("Forever").tag(0)
                }
                Button("Clear all history", role: .destructive) {
                    confirmClearHistory = true
                }
                .confirmationDialog("Clear all history?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
                    Button("Clear all, including pinned", role: .destructive) {
                        persistence.deleteAllHistory()
                    }
                } message: {
                    Text("This removes every saved run on all your devices.")
                }
            }

            Section("Accessibility") {
                Toggle("Dyslexia-friendly font", isOn: $dyslexiaFont)
                LabeledContent("Step text size") {
                    Slider(value: $stepTextScale, in: 0.8...1.6, step: 0.1) {
                        Text("Step text size")
                    }
                    .frame(maxWidth: 200)
                }
            }

            Section("About") {
                LabeledContent("Version", value: Self.appVersion)
                LabeledContent("On-device AI", value: OnDeviceStatus.current)
                if let error = persistence.loadError {
                    LabeledContent("Storage", value: error.localizedDescription)
                        .foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}

// MARK: - API key

private struct APIKeyRow: View {
    let calmMode: Bool

    @State private var draft = ""
    @State private var hasKey = KeychainStore.claudeAPIKey.hasValue
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if hasKey {
                LabeledContent("Claude API key") {
                    Label("Saved", systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                }
                Button("Remove key", role: .destructive, action: remove)
            } else {
                SecureField("Claude API key", text: $draft, prompt: Text("sk-ant-…"))
                    .textContentType(.password)
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .autocorrectionDisabled()
                    .onSubmit(save)
                HStack {
                    Button("Paste") {
                        if let text = Clipboard.string { draft = text }
                    }
                    Button("Save key", action: save)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Text(TinkerCopy.apiKeyMissing.text(calm: calmMode))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            // TODO(M1): "Test key" button once ClaudeEngine exists.
            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func save() {
        let key = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return }
        do {
            try KeychainStore.claudeAPIKey.save(key)
            draft = ""
            hasKey = true
            message = TinkerCopy.apiKeySaved.text(calm: calmMode)
        } catch {
            message = TinkerCopy.saveFailed.text(calm: calmMode)
        }
    }

    private func remove() {
        do {
            try KeychainStore.claudeAPIKey.delete()
            hasKey = false
            message = nil
        } catch {
            message = TinkerCopy.saveFailed.text(calm: calmMode)
        }
    }
}

// MARK: - Helpers

enum OnDeviceStatus {
    static var current: String {
        switch SystemLanguageModel.default.availability {
        case .available:
            "Ready"
        case .unavailable(.deviceNotEligible):
            "Not supported on this device"
        case .unavailable(.appleIntelligenceNotEnabled):
            "Apple Intelligence is off"
        case .unavailable(.modelNotReady):
            "Downloading…"
        case .unavailable:
            "Unavailable"
        }
    }
}

enum Clipboard {
    static var string: String? {
        #if os(macOS)
        NSPasteboard.general.string(forType: .string)
        #else
        UIPasteboard.general.string
        #endif
    }
}

struct SpiceLevelLabel: View {
    let level: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { index in
                Image(systemName: "flame.fill")
                    .foregroundStyle(index <= level ? AnyShapeStyle(.red) : AnyShapeStyle(.quaternary))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Spice level \(level) of 5")
    }
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environment(PersistenceController.preview)
}
