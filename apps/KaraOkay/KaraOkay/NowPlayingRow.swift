//
//  NowPlayingRow.swift
//  KaraOkay
//

import MediaPlayer
import SwiftUI

/// The Music app's current track with a play/pause button.
struct NowPlayingRow: View {
    let model: NowPlayingMonitor

    @Environment(\.openURL) private var openURL

    /// Opens the Music app.
    private static let musicURL = URL(string: "music://")

    var body: some View {
        switch model.authorization {
        case .authorized:
            trackRow
        case .notDetermined:
            Button("Allow Music Access") {
                Task { await model.start() }
            }
        default:
            Label("Music access is off. Enable it in Settings › \(AppName.display).", systemImage: AppGlyph.music)
                .foregroundStyle(.secondary)
        }
    }

    private var trackRow: some View {
        HStack(spacing: 12) {
            // Tapping the track opens Apple Music. It's a separate button from play/pause below,
            // so a play/pause tap doesn't also launch Music.
            Button {
                if let url = Self.musicURL { openURL(url) }
            } label: {
                HStack(spacing: 12) {
                    artwork
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.title ?? "Nothing playing")
                            .font(.headline)
                            .lineLimit(2)
                        if let artist = model.artist {
                            Text(artist)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .multilineTextAlignment(.leading)

                    Spacer(minLength: 8)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Opens Apple Music")

            Button {
                model.togglePlayPause()
            } label: {
                Image(systemName: AppGlyph.playPause(isPlaying: model.isPlaying))
                    .font(.title2)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.borderless)  // keeps the rest of the row from acting as a button
            .accessibilityLabel(model.isPlaying ? "Pause" : "Play")
            .sensoryFeedback(.selection, trigger: model.isPlaying)
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if let image = model.artwork {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Color.secondary.opacity(0.15)
                Image(systemName: AppGlyph.music)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
