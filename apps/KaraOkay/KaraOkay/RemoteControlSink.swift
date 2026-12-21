//
//  RemoteControlSink.swift
//  KaraOkay
//

import MediaPlayer
import SwiftUI
import UIKit

/// Registers for every transport command on the shared command center and answers
/// `.success` without doing anything, so headset button presses are swallowed instead of
/// reaching Apple Music. The system only sends commands to the Now Playing app, so this
/// publishes Now Playing info while monitoring is live.
final class RemoteCommandBlocker {
    static let shared = RemoteCommandBlocker()

    private var registrations: [(command: MPRemoteCommand, token: Any)] = []

    func activate() {
        guard registrations.isEmpty else { return }
        let center = MPRemoteCommandCenter.shared()
        let commands: [MPRemoteCommand] = [
            center.playCommand,
            center.pauseCommand,
            center.stopCommand,
            center.togglePlayPauseCommand,
            center.nextTrackCommand,
            center.previousTrackCommand,
            center.seekForwardCommand,
            center.seekBackwardCommand,
        ]
        for command in commands {
            command.isEnabled = true
            // @Sendable: the system may call this off the main actor, and it touches no state.
            let token = command.addTarget { @Sendable _ in .success }
            registrations.append((command, token))
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: AppName.name,
            MPNowPlayingInfoPropertyIsLiveStream: true,
            MPNowPlayingInfoPropertyPlaybackRate: 1.0,
        ]
    }

    func deactivate() {
        for registration in registrations {
            registration.command.removeTarget(registration.token)
        }
        registrations.removeAll()
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}

/// Makes the app first responder for remote-control events (e.g. the inline
/// headphone button) and deliberately ignores them, so a button press while
/// singing doesn't pause or skip Apple Music.
struct RemoteControlSink: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> RemoteControlViewController {
        RemoteControlViewController()
    }

    func updateUIViewController(_ uiViewController: RemoteControlViewController, context: Context) {}
}

final class RemoteControlViewController: UIViewController {
    override var canBecomeFirstResponder: Bool { true }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.isUserInteractionEnabled = false
        // The responder is resigned when the app backgrounds, so claim it again on return.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(claimRemoteControl),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        claimRemoteControl()
    }

    @objc private func claimRemoteControl() {
        UIApplication.shared.beginReceivingRemoteControlEvents()
        becomeFirstResponder()
    }

    /// Intentionally does nothing: the event is consumed here and goes no further.
    override func remoteControlReceived(with event: UIEvent?) {}
}
