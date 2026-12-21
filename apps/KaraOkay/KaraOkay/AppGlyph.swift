//
//  AppGlyph.swift
//  KaraOkay
//
//  Every SF Symbol the app uses lives here, so a glyph can be changed in one place.
//  NOTE: Keep this file identical to KaraOkayLive/AppGlyph.swift (the widget extension is a
//  separate target and can't see this one). Unused members in either copy are harmless.
//

/// SF Symbol names.
enum AppGlyph {
    // MARK: Monitoring
    static let power = "power"
    static let micOn = "mic.fill"
    static let micMuted = "mic.slash.fill"

    /// The mic glyph for the current monitor state.
    static func mic(muted: Bool) -> String {
        muted ? micMuted : micOn
    }

    // MARK: Now Playing
    static let music = "music.note"
    static let play = "play.fill"
    static let pause = "pause.fill"

    static func playPause(isPlaying: Bool) -> String {
        isPlaying ? pause : play
    }

    // MARK: Effects
    static let distortion = "ear.trianglebadge.exclamationmark"
    static let echo = "waveform"
    static let reverb = "space"

    // MARK: Alerts and help
    static let warning = "exclamationmark.triangle.fill"
    static let stopEverything = "exclamationmark"
    static let help = "questionmark.circle"
}
