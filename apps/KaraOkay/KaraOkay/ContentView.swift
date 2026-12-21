//
//  ContentView.swift
//  KaraOkay
//
//  Created by Jocelyn Manger on 12/10/26.
//

import SwiftUI

struct ContentView: View {
    @State private var monitor = MicMonitor()
    @State private var activity = MonitorActivityController()
    @State private var effectDetail: EffectKind?
    @State private var nowPlaying = NowPlayingMonitor()
    @State private var showHelp = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        PowerButton(isOn: monitor.isRunning) { toggleMonitoring() }
                        LevelMeter(level: monitor.level, peak: monitor.peak)
                            .frame(height: 56)
                            .accessibilityElement()
                            .accessibilityLabel("Microphone level")
                            .accessibilityValue(
                                monitor.isClipping
                                    ? "\(Int(monitor.level * 100)) percent, clipping"
                                    : "\(Int(monitor.level * 100)) percent"
                            )
                    }
                    // Equal padding all round so the button sits centred in the card; 16 pt is
                    // enough for its shadow, which the row would otherwise clip.
                    .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
                } header: {
                    // CLIP lives in the header, outside the row, so the list can't clip it.
                    // It fades rather than appears, so the header doesn't change height.
                    HStack {
                        Text("Level")
                        Text("ON AIR")
                            .font(.caption2.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(.red, in: Capsule())
                            .opacity(monitor.isRunning ? 1 : 0)
                            .animation(.easeInOut(duration: 0.25), value: monitor.isRunning)
                            .accessibilityHidden(true)  // the power button already announces its state
                        Spacer()
                        Text("CLIP")
                            .font(.caption.bold())
                            .foregroundStyle(.red)
                            .opacity(monitor.isClipping ? 1 : 0)
                            .animation(.easeOut(duration: 0.15), value: monitor.isClipping)
                            .accessibilityHidden(true)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if !monitor.routeDescription.isEmpty {
                            Text(monitor.routeDescription)
                        }
                        Text("Start Apple Music's Sing mode as usual. \(AppName.name) mixes with it and keeps running in the background.")
                    }
                }

                if monitor.isRunning && !monitor.isHeadphoneRoute && !monitor.isMuted {
                    Section {
                        Label("Use headphones to avoid feedback, or mute the monitor.", systemImage: AppGlyph.warning)
                            .foregroundStyle(.orange)
                    }
                }

                Section("Now Playing") {
                    NowPlayingRow(model: nowPlaying)
                }

                Section("Mix") {
                    LabeledSlider(
                        title: "Mic gain",
                        value: $monitor.gainDB,
                        range: -20...24,
                        valueText: String(format: "%+.0f dB", monitor.gainDB)
                    )
                    LabeledSlider(
                        title: "Monitor volume",
                        value: $monitor.monitorVolume,
                        range: 0...1,
                        valueText: "\(Int(monitor.monitorVolume * 100))%"
                    )
                    Toggle("Mute monitor (meter only)", isOn: $monitor.isMuted)
                    Toggle("Low-cut filter (80 Hz)", isOn: $monitor.lowCutEnabled)
                }

                Section {
                    EffectsRow(monitor: monitor, detail: $effectDetail)
                } header: {
                    Text("Effects")
                } footer: {
                    Text("Tap to switch an effect on or off. Press and hold to adjust it.")
                }

                Section {
                    StopEverythingButton { stopEverything() }
                } footer: {
                    Text("Stops the microphone and ends the Dynamic Island / Lock Screen activity.")
                }

                if monitor.permissionDenied {
                    Section {
                        Text("Microphone access is off. Enable it in Settings › \(AppName.display).")
                            .foregroundStyle(.red)
                    }
                }
                if let message = monitor.errorMessage {
                    Section {
                        Text(message).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(AppName.display)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showHelp = true
                    } label: {
                        Image(systemName: AppGlyph.help)
                    }
                    .accessibilityLabel("Help")
                }
            }
            .sheet(isPresented: $showHelp) {
                HelpView()
            }
        }
        .background(RemoteControlSink())
        .sheet(item: $effectDetail) { kind in
            EffectDetailView(monitor: monitor, kind: kind)
                .presentationDetents([.medium, .large])
        }
        .task { await nowPlaying.start() }
        .onChange(of: scenePhase) { _, phase in
            // Playback may have changed while we were away.
            if phase == .active { nowPlaying.refresh() }
        }
        .onChange(of: monitor.isRunning) { _, isRunning in
            // The monitor can stop itself (e.g. headset unplugged); don't leave the activity up.
            if !isRunning { activity.stop() }
        }
        .onChange(of: monitor.level) { pushActivityUpdate() }
        .onChange(of: monitor.gainDB) { pushActivityUpdate() }
        .onChange(of: monitor.isMuted) { pushActivityUpdate() }
        .onChange(of: monitor.isClipping) { pushActivityUpdate() }
    }

    private var activityState: MonitorAttributes.ContentState {
        .init(
            level: monitor.level,
            peak: monitor.peak,
            isClipping: monitor.isClipping,
            gainDB: monitor.gainDB,
            isMuted: monitor.isMuted
        )
    }

    private func pushActivityUpdate() {
        guard monitor.isRunning else { return }
        activity.update(with: activityState)
    }

    private func stopEverything() {
        monitor.stop()
        Task { await activity.endAll() }
    }

    private func toggleMonitoring() {
        if monitor.isRunning {
            monitor.stop()
            activity.stop()
        } else {
            Task {
                await monitor.start()
                if monitor.isRunning {
                    activity.start(with: activityState)
                }
            }
        }
    }
}

/// Red "Stop Everything" button. The colour is set on the whole label so the icon matches the
/// text; the destructive role alone left the icon in the accent colour.
struct StopEverythingButton: View {
    let action: () -> Void

    var body: some View {
        Button(role: .destructive, action: action) {
            Label("Stop Everything", systemImage: AppGlyph.stopEverything)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity)
        }
    }
}

/// Slider with a title and a trailing value readout.
struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let valueText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range)
                .accessibilityLabel(title)
                .accessibilityValue(valueText)
        }
    }
}

/// Horizontal segmented level meter with a peak marker.
struct LevelMeter: View {
    let level: Double
    let peak: Double

    private let segments = 30

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 2
            let width = (proxy.size.width - spacing * CGFloat(segments - 1)) / CGFloat(segments)
            HStack(spacing: spacing) {
                ForEach(0..<segments, id: \.self) { index in
                    let position = Double(index + 1) / Double(segments)
                    let lit = position <= level
                    let isPeak = Int((peak * Double(segments)).rounded(.up)) - 1 == index
                    RoundedRectangle(cornerRadius: 2)
                        .fill(color(at: position))
                        .opacity(lit || isPeak ? 1 : 0.15)
                        .frame(width: width)
                }
            }
        }
    }

    private func color(at position: Double) -> Color {
        switch position {
        case ..<0.7: .green
        case ..<0.9: .yellow
        default: .red
        }
    }
}

#Preview {
    ContentView()
}

#Preview("Stop Everything") {
    Form {
        Section {
            StopEverythingButton {}
        }
    }
}

#Preview("Meter clipping") {
    Form {
        Section {
            HStack(spacing: 16) {
                PowerButton(isOn: true) {}
                LevelMeter(level: 0.95, peak: 1)
                    .frame(height: 56)
            }
            .listRowInsets(EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16))
        } header: {
            HStack {
                Text("Level")
                Text("ON AIR")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.red, in: Capsule())
                Spacer()
                Text("CLIP")
                    .font(.caption.bold())
                    .foregroundStyle(.red)
            }
        }
    }
}
