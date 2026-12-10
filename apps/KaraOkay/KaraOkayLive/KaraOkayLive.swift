//
//  KaraOkayLive.swift
//  KaraOkayLive
//
//  Created by Jocelyn Manger on 12/10/26.
//

import ActivityKit
import WidgetKit
import SwiftUI

struct KaraOkayLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: MonitorAttributes.self) { context in
            // Lock Screen / banner
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(context.attributes.title, systemImage: AppGlyph.mic(muted: context.state.isMuted))
                        .font(.headline)
                    Spacer()
                    GainText(state: context.state)
                }
                MeterBar(state: context.state, segments: 24)
                    .frame(height: 14)
            }
            .padding()
            .activityBackgroundTint(.black.opacity(0.6))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: AppGlyph.mic(muted: context.state.isMuted))
                        .font(.title2)
                        .foregroundStyle(tint(for: context.state))
                }
                DynamicIslandExpandedRegion(.trailing) {
                    GainText(state: context.state)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.isClipping ? "CLIPPING" : context.attributes.title)
                        .font(.caption.bold())
                        .foregroundStyle(context.state.isClipping ? .red : .secondary)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    MeterBar(state: context.state, segments: 24)
                        .frame(height: 14)
                        .padding(.top, 4)
                }
            } compactLeading: {
                Image(systemName: AppGlyph.mic(muted: context.state.isMuted))
                    .foregroundStyle(tint(for: context.state))
            } compactTrailing: {
                MeterBar(state: context.state, segments: 5)
                    .frame(width: 30, height: 10)
            } minimal: {
                Image(systemName: AppGlyph.micOn)
                    .foregroundStyle(tint(for: context.state))
            }
            .keylineTint(tint(for: context.state))
        }
    }
}

private func tint(for state: MonitorAttributes.ContentState) -> Color {
    if state.isClipping { return .red }
    return state.level > 0.7 ? .yellow : .green
}

private struct GainText: View {
    let state: MonitorAttributes.ContentState

    var body: some View {
        Text(String(format: "%+.0f dB", state.gainDB))
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
    }
}

/// Segmented level bar, matching the in-app meter.
private struct MeterBar: View {
    let state: MonitorAttributes.ContentState
    let segments: Int

    var body: some View {
        HStack(spacing: 2) {
            ForEach(0..<segments, id: \.self) { index in
                let position = Double(index + 1) / Double(segments)
                RoundedRectangle(cornerRadius: 2)
                    .fill(color(at: position))
                    .opacity(position <= state.level ? 1 : 0.2)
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

extension MonitorAttributes {
    fileprivate static var preview: MonitorAttributes { MonitorAttributes() }
}

extension MonitorAttributes.ContentState {
    fileprivate static var quiet: Self { .init(level: 0.2, peak: 0.3, isClipping: false, gainDB: 0, isMuted: false) }
    fileprivate static var loud: Self { .init(level: 0.95, peak: 1, isClipping: true, gainDB: 6, isMuted: false) }
}

#Preview("Lock Screen", as: .content, using: MonitorAttributes.preview) {
    KaraOkayLive()
} contentStates: {
    MonitorAttributes.ContentState.quiet
    MonitorAttributes.ContentState.loud
}
