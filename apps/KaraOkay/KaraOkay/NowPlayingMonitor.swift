//
//  NowPlayingMonitor.swift
//  KaraOkay
//

import MediaPlayer
import Observation
import UIKit

/// Mirrors the Music app's current track and play/pause state, and can toggle playback.
/// Uses the system music player, so it controls the same playback Sing mode is using.
@Observable
final class NowPlayingMonitor {
    private(set) var title: String?
    private(set) var artist: String?
    private(set) var artwork: UIImage?
    private(set) var isPlaying = false
    private(set) var authorization = MPMediaLibrary.authorizationStatus()

    var hasItem: Bool { title != nil }

    private let player = MPMusicPlayerController.systemMusicPlayer
    private var observers: [Task<Void, Never>] = []

    /// Asks for Media Library access if needed, then starts following Music.
    func start() async {
        if authorization == .notDetermined {
            authorization = await MPMediaLibrary.requestAuthorization()
        }
        guard authorization == .authorized else { return }
        refresh()
        guard observers.isEmpty else { return }

        player.beginGeneratingPlaybackNotifications()
        let center = NotificationCenter.default
        observers = [
            Task { [weak self] in
                for await _ in center.notifications(named: .MPMusicPlayerControllerNowPlayingItemDidChange) {
                    self?.refresh()
                }
            },
            Task { [weak self] in
                for await _ in center.notifications(named: .MPMusicPlayerControllerPlaybackStateDidChange) {
                    self?.refresh()
                }
            },
        ]
    }

    func refresh() {
        guard authorization == .authorized else { return }
        let item = player.nowPlayingItem
        title = item?.title
        artist = item?.artist
        artwork = item?.artwork?.image(at: CGSize(width: 120, height: 120))
        isPlaying = player.playbackState == .playing
    }

    func togglePlayPause() {
        if isPlaying {
            player.pause()
        } else {
            player.play()
        }
        // Optimistic; the playback-state notification reconciles it.
        isPlaying.toggle()
    }
}
