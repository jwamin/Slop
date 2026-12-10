//
//  HelpView.swift
//  KaraOkay
//

import SwiftUI

/// Guidance on setting levels and on microphones with inline buttons.
struct HelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                levelsSection
                microphoneSection
                buttonsSection
                effectsSection
            }
            .navigationTitle("Help")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: Sections

    private var levelsSection: some View {
        Section {
            HelpItem(
                "\(AppName.name) can't hear or change the song",
                "Apple Music plays in its own audio session, so \(AppName.name) only sees your microphone. It can't measure the song or turn it down. Use Music's own controls for that; in Sing mode, the vocals slider turns the original singer down."
            )
            HelpItem(
                "1. Set Mic gain",
                "Sing at your normal volume and watch the meter. Aim to peak around 70–85%, with occasional yellow and no CLIP. Gain acts before the effects, so this keeps the signal clean. A quiet mic needs more gain; a hot one needs less."
            )
            HelpItem(
                "2. Set Monitor volume",
                "This is how loud you are against the song. It tops out at 100%, so if you're still too quiet there, raise Mic gain instead."
            )
            HelpItem(
                "3. Set the phone volume last",
                "The volume buttons change the song and your voice together. They set overall loudness, not the balance."
            )
        } header: {
            Text("Matching your voice to the song")
        }
    }

    private var microphoneSection: some View {
        Section {
            HelpItem(
                "An external microphone is required",
                "\(AppName.name) never uses the iPhone's built-in microphone. It won't start without a headset, USB or Bluetooth mic, and it stops itself if the mic is unplugged."
            )
            HelpItem(
                "Line-level microphones",
                "Some mics, such as the teenage engineering EP-2350, output line level, which is much hotter than a headset mic input expects. If the sound is distorted even at minimum gain, the signal is clipping before the phone. Use an audio interface with a line input, or an attenuator."
            )
            HelpItem(
                "Bluetooth microphones",
                "Bluetooth headset mics use the hands-free profile, which lowers audio quality for both your voice and the song. Wired or USB is better."
            )
        } header: {
            Text("Microphones")
        }
    }

    private var buttonsSection: some View {
        Section {
            HelpItem(
                "Siri can't be blocked",
                "Holding an inline button opens Siri inside iOS, before any app sees it. \(AppName.name) can't stop that. Check Settings › Siri for the ways Siri can be invoked, or avoid the button signal altogether by connecting through an audio interface that carries only audio."
            )
            HelpItem(
                "Short presses",
                "While monitoring, \(AppName.name) asks iOS to send play, pause and skip presses to it and ignores them, so they don't pause Music. iOS may not allow this while Music keeps playing, so test it with your mic."
            )
            HelpItem(
                "Microphone buttons may do something else",
                "Buttons on a mic can control the mic's own effects or samples, not the phone. If it has its own effects, keep \(AppName.name)'s effects low or off so they don't stack."
            )
        } header: {
            Text("Inline buttons")
        }
    }

    private var effectsSection: some View {
        Section {
            HelpItem(
                "Using the effects",
                "Tap Distortion, Echo or Reverb to switch it on or off. Press and hold to adjust it or reset it to its defaults. This works whether or not monitoring is running."
            )
        } header: {
            Text("Effects")
        }
    }
}

private struct HelpItem: View {
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    init(_ title: LocalizedStringKey, _ message: LocalizedStringKey) {
        self.title = title
        self.message = message
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    HelpView()
}
