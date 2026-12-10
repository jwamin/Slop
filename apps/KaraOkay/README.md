# Karaokay

An iPhone app that monitors your microphone while Apple Music's Sing (karaoke) mode is playing. It plays your voice back through your headphones, shows a live level meter, lets you adjust gain, and adds optional distortion, echo and reverb. A Live Activity shows the level in the Dynamic Island and on the Lock Screen.

> **Status:** works on a device with a standard external microphone, as reported by the author. Still unconfirmed: the Dynamic Island layout, line-level mics such as the teenage engineering EP-2350, and intercepting inline headset button presses (see [Known limitations](#known-limitations)).

## Requirements

- Xcode 27 and an iOS 27 device. The mic and Dynamic Island behaviour can't be properly tested in the Simulator.
- A Dynamic Island iPhone for the compact and expanded views. Other iPhones still get the Lock Screen activity.
- An **external microphone**: a wired headset, USB or Bluetooth mic (such as AirPods). Karaokay never uses the iPhone's built-in microphone. It refuses to start without an external mic, and stops itself if the route falls back to the built-in one, for example when a headset is unplugged.
- Headphones. Without them the mic feeds back through the speaker.

## Using it

1. Start Apple Music and turn on Sing as usual.
2. Open Karaokay and press the round **power button** next to the meter, then allow microphone access. An **ON AIR** label appears while monitoring.
3. Set your levels (see the in-app Help, the **?** button) and switch effects on or off.
4. Switch back to Music. Monitoring continues in the background and the Live Activity stays up.
5. When you're done, press the power button again, or tap **Stop Everything** to also end every Live Activity.

### Controls

| Control | What it does |
|---|---|
| Power button | Big round start/stop switch for monitoring, with press animation and haptics. Red and glowing when on air |
| ON AIR / CLIP | Shown next to the "Level" heading: ON AIR while monitoring, CLIP when the signal has hit full scale |
| Level meter | Mic level after gain and before effects, with a peak marker |
| Now Playing | The track currently playing in Apple Music, with a play/pause button. Tap the track to open Apple Music. Needs Media Library permission |
| Mic gain | -20 to +24 dB |
| Monitor volume | How loud your voice is in your headphones |
| Mute monitor | Keeps the meter running but silences your voice in the output |
| Low-cut filter | 80 Hz high-pass to cut handling noise and plosives |
| Effects | Three icon buttons. Tap to toggle, press and hold for settings. Text labels appear when VoiceOver, Button Shapes or an accessibility text size is on |
| Help (?) | Guidance on matching your voice to the song, microphones and inline buttons |
| Stop Everything | Stops the mic and ends all Live Activities, including stuck ones from earlier launches |

### Setting levels

Karaokay can't hear or change the song: Apple Music plays in its own audio session. Turn the song down with Music's own controls (in Sing mode, the vocals slider). For your voice:

1. Set **Mic gain** while singing at your normal volume. Aim to peak around 70-85% on the meter, with no CLIP.
2. Set **Monitor volume** for the balance against the song. It tops out at 100%, so raise gain if you're still too quiet.
3. Set the phone volume last. It changes the song and your voice together.

### Effects

All effects start off and can be changed whether monitoring is running or stopped. Each detail sheet has a **Reset to Defaults** button, which restores the settings but leaves the effect on or off as it was.

| Effect | Controls | Defaults |
|---|---|---|
| Distortion | Style (Overdrive, Fuzz, Radio, Broken Speaker, Lo-Fi), Drive -20 to +20 dB, Mix 0-100% | Overdrive, 0 dB, 25% |
| Echo | Time 50-1000 ms, Repeats 0-80%, Tone 1-16 kHz, Mix 0-100% | 280 ms, 30%, 6 kHz, 20% |
| Reverb | Space (7 presets, Small Room to Cathedral), Mix 0-100% | Medium Hall, 25% |

Signal chain: mic, gain, distortion, echo, reverb, monitor output.

## How it works

- **Coexisting with Music:** the audio session is `playAndRecord` with `mixWithOthers`, so Music keeps playing. The Background Audio mode keeps the engine alive when the app isn't in the foreground.
- **External mic only:** the session selects a non-built-in input and checks the route afterwards. If the route ever falls back to the built-in mic, the engine stops and the Live Activity ends. `allowBluetoothHFP` is enabled so Bluetooth headset mics appear as inputs.
- **Audio engine:** `AVAudioEngine` with an EQ node for gain and the low-cut, `AVAudioUnitDistortion`, `AVAudioUnitDelay` and `AVAudioUnitReverb`. Effects are bypassed rather than removed, so toggling doesn't rebuild the graph. The meter uses `installAudioTap`, which hands over read-only, Sendable buffers.
- **Recovery:** the engine restarts after route changes (headphones plugged in) and after interruptions.
- **Dynamic Island:** ActivityKit Live Activity, throttled to at most two updates per second and only when the visible meter changes, since updates are budgeted. The meter in the Island is a coarse indicator, not a smooth one.
- **Now Playing:** `MPMusicPlayerController.systemMusicPlayer` mirrors Music's current track and play state and controls playback.
- **Remote controls:** while monitoring, the app registers every transport command with `MPRemoteCommandCenter`, returns success without acting, and publishes Now Playing info. It is also first responder for UIKit remote-control events. The aim is that an inline headphone button press doesn't pause Music. iOS only delivers these events to the Now Playing app, so see the limitations below.

## Project layout

| Path | Purpose |
|---|---|
| `KaraOkay/MicMonitor.swift` | Audio session, engine, effects chain, metering, recovery, external-mic enforcement |
| `KaraOkay/EffectSettings.swift` | Effect settings, ranges, defaults and presets |
| `KaraOkay/ContentView.swift` | Main screen: power button, meter, mix controls |
| `KaraOkay/AppName.swift` | The app's two names in one place: `AppName.display` ("KaraOK") and `AppName.name` ("Karaokay") |
| `KaraOkay/AppGlyph.swift` | Every SF Symbol name in one place (**duplicated** in `KaraOkayLive/`, see below) |
| `KaraOkay/PowerButton.swift` | The round monitoring button and its style |
| `KaraOkay/EffectsViews.swift` | Effect toggle buttons and detail sheet |
| `KaraOkay/HelpView.swift` | In-app guidance on levels, microphones and inline buttons |
| `KaraOkay/MonitorActivityController.swift` | Starts, updates and ends the Live Activity |
| `KaraOkay/NowPlayingMonitor.swift`, `NowPlayingRow.swift` | Follows Music's current track; play/pause |
| `KaraOkay/RemoteControlSink.swift` | Swallows remote-control events |
| `KaraOkay/MonitorAttributes.swift` | Live Activity data (**duplicated**, see below) |
| `KaraOkay/KaraOkayIcon.icon` | Icon Composer app icon |
| `KaraOkayLive/` | Widget extension: Dynamic Island and Lock Screen UI |

### Keep the duplicated files identical

Two files exist as separate copies, one per target, because the widget extension can't see the app's files:

- `MonitorAttributes.swift`: ActivityKit matches the app's and the extension's types by name and Codable shape, so if they drift apart the activity silently stops updating.
- `AppGlyph.swift`: every SF Symbol name used by the app and the Live Activity. Change a glyph there, and apply the same change to the other copy.

To fix this properly, make each one file and add it to both targets in Xcode's File Inspector.

## Configuration

Set through Info.plist and build settings on the app target:

- `NSMicrophoneUsageDescription`: microphone permission prompt
- `NSAppleMusicUsageDescription`: Media Library permission for the Now Playing row
- `NSSupportsLiveActivities` and `NSSupportsLiveActivitiesFrequentUpdates`
- `UIBackgroundModes`: `audio`
- `CFBundleDisplayName`: `KaraOK`. Naming: the app icon label, the screen heading and the Settings entry say "KaraOK"; everywhere else, including in-app text and this document, the app is "Karaokay"
- `ASSETCATALOG_COMPILER_APPICON_NAME`: `KaraOkayIcon`

`AppIcon.appiconset` in the asset catalog is an unused empty template left over from the project template.

## Known limitations

- **Siri can't be blocked.** Holding an inline headset button opens Siri inside iOS, before any app sees it. Check Settings > Siri, or connect through an audio interface that carries only audio and no button signalling.
- **Short-press interception is unconfirmed and may not work.** The system sends headset button events only to the Now Playing app, and a session using `mixWithOthers` (needed so Music keeps playing) may never be given that role. Making the session non-mixable would claim the role but interrupt Music, so it isn't done.
- **Line-level microphones** (such as the EP-2350, which outputs line level) can clip before the phone, which the gain control can't fix. Use an audio interface with a line input or an attenuator. If the mic has its own effects, keep Karaokay's low or off so they don't stack.
- The Now Playing row shows "Nothing playing" when Music uses a Home Sharing library, because iOS returns no current track there. Whether streamed (non-library) tracks report title and artist is unconfirmed.
- Latency isn't measured. The session asks for a 5 ms I/O buffer, but the system decides, and Bluetooth adds noticeable delay. Wired or USB is best for monitoring.
- Bluetooth headset mics use the HFP profile, which lowers audio quality for both input and output.
- A brief window exists between a headset being unplugged and Karaokay shutting down, during which the route may use the built-in mic. App code can't close it.
- Settings aren't saved between launches.
