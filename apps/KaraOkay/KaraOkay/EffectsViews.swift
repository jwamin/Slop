//
//  EffectsViews.swift
//  KaraOkay
//

import SwiftUI

/// Three effect toggles. Tap switches an effect on or off; long press opens its detail sheet.
struct EffectsRow: View {
    let monitor: MicMonitor
    @Binding var detail: EffectKind?

    var body: some View {
        HStack(spacing: 12) {
            ForEach(EffectKind.allCases) { kind in
                EffectToggle(kind: kind, isOn: monitor.isEnabled(kind)) {
                    monitor.toggle(kind)
                } onLongPress: {
                    detail = kind
                }
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
    }
}

private struct EffectToggle: View {
    let kind: EffectKind
    let isOn: Bool
    let onTap: () -> Void
    let onLongPress: () -> Void

    @State private var longPressCount = 0
    @State private var longPressFired = false
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @Environment(\.accessibilityShowButtonShapes) private var showButtonShapes
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Icon-only by default; text labels appear when an accessibility setting is on.
    private var showsLabel: Bool {
        voiceOverEnabled || showButtonShapes || dynamicTypeSize.isAccessibilitySize
    }

    var body: some View {
        Button {
            // A long press also ends in a button release; don't toggle after opening settings.
            if longPressFired {
                longPressFired = false
            } else {
                onTap()
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: kind.systemImage)
                    .font(.title2)
                if showsLabel {
                    Text(kind.title)
                        .font(.caption.bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 68)
        }
        .buttonStyle(EffectButtonStyle(isOn: isOn))
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                longPressFired = true
                longPressCount += 1
                onLongPress()
            }
        )
        .sensoryFeedback(.selection, trigger: isOn)
        .sensoryFeedback(.impact(weight: .medium), trigger: longPressCount)
        .accessibilityLabel(kind.title)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityHint("Double tap to toggle. Hold to adjust settings.")
        .accessibilityAction(named: "Adjust settings", onLongPress)
    }
}

/// Pill-shaped toggle look with a press animation and a light haptic on touch-down.
private struct EffectButtonStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isOn ? Color.white : Color.primary)
            .background(
                isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.secondary.opacity(0.15)),
                in: RoundedRectangle(cornerRadius: 14)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in
                pressed
            }
    }
}

/// Settings for one effect, with a reset-to-defaults button.
struct EffectDetailView: View {
    @Bindable var monitor: MicMonitor
    let kind: EffectKind

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Enabled", isOn: enabledBinding)
                }

                switch kind {
                case .distortion: distortionControls
                case .echo: echoControls
                case .reverb: reverbControls
                }

                Section {
                    Button("Reset to Defaults", role: .destructive) {
                        monitor.reset(kind)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var enabledBinding: Binding<Bool> {
        Binding(
            get: { monitor.isEnabled(kind) },
            set: { _ in monitor.toggle(kind) }
        )
    }

    // MARK: Per-effect controls

    @ViewBuilder
    private var distortionControls: some View {
        Section {
            Picker("Style", selection: $monitor.distortion.preset) {
                ForEach(DistortionPreset.allCases) { Text($0.title).tag($0) }
            }
            LabeledSlider(
                title: "Drive",
                value: $monitor.distortion.drive,
                range: DistortionSettings.driveRange,
                valueText: String(format: "%+.0f dB", monitor.distortion.drive)
            )
            LabeledSlider(
                title: "Mix",
                value: $monitor.distortion.mix,
                range: DistortionSettings.mixRange,
                valueText: "\(Int(monitor.distortion.mix))%"
            )
        }
    }

    @ViewBuilder
    private var echoControls: some View {
        Section {
            LabeledSlider(
                title: "Time",
                value: $monitor.echo.time,
                range: EchoSettings.timeRange,
                valueText: "\(Int(monitor.echo.time * 1000)) ms"
            )
            LabeledSlider(
                title: "Repeats",
                value: $monitor.echo.feedback,
                range: EchoSettings.feedbackRange,
                valueText: "\(Int(monitor.echo.feedback))%"
            )
            LabeledSlider(
                title: "Tone",
                value: $monitor.echo.tone,
                range: EchoSettings.toneRange,
                valueText: String(format: "%.1f kHz", monitor.echo.tone / 1000)
            )
            LabeledSlider(
                title: "Mix",
                value: $monitor.echo.mix,
                range: EchoSettings.mixRange,
                valueText: "\(Int(monitor.echo.mix))%"
            )
        }
    }

    @ViewBuilder
    private var reverbControls: some View {
        Section {
            Picker("Space", selection: $monitor.reverb.preset) {
                ForEach(ReverbPreset.allCases) { Text($0.title).tag($0) }
            }
            LabeledSlider(
                title: "Mix",
                value: $monitor.reverb.mix,
                range: ReverbSettings.mixRange,
                valueText: "\(Int(monitor.reverb.mix))%"
            )
        }
    }
}
