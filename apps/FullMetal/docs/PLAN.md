# FullMetal: plan

Status: **proposal, awaiting approval**. Drafted 2026-12-25.

Evidence labels:
- **[probe]** queried on an M4, macOS 27.3
- **[SDK]** checked against the installed SDK 27 headers
- **[table]** Apple's Metal Feature Set Tables, 23 Oct 2026
- **[unverified]** not confirmed

Nothing has been rendered, built or tested yet.

## Decisions (2026-12-25)

- **Platforms:** macOS + iOS/iPadOS first. tvOS later, visionOS last.
- **Minimum hardware:** Apple9 (M3 / A17 Pro or newer) for the full game, one ray-traced lighting path. Older devices get an "unsupported" screen from M3. Whether the App Store listing can be limited to these devices is [unverified].
- **API breadth:** the core game uses what helps it; a later showcase milestone adds placement sparse, ML/MPSGraph and MetalIO as real, optional features.
- **Setting:** an island with a large round futuristic building, waves lapping at the shore. The building's areas and the outdoors give the different environments. It is an original design that evokes a ring campus: no Apple name, logo or copy of the real Apple Park.
- **Enemies (assumed, not yet confirmed):** waves of rogue machines.

### Environments

| Environment | Rendering it exercises | First appears |
|---|---|---|
| Beach and shoreline | Water, foam, wet sand, sun and sky | M1 (one slice) |
| Inner courtyard garden | Vegetation, outdoor shadows | M1 (basic), M2 (dense) |
| Ring atrium (glass) | Reflections, sun through glazing | M1 (basic), M3 |
| Labs and server halls | Emissive and point lights, GI | M2 |
| Underground works | Darkness, shadows, haze | M2 |

M1 was first planned as one wedge of the ring. At the user's request it is now the complete ring round a garden, on a round island.

## 0. Findings that shape the plan

1. The M4 is `apple9` + `metal4`, not `apple10`. Ray tracing (including from render), placement sparse, variable rasterization rate and all four MetalFX effects with Metal 4 encoding are supported. Temporal input scale range is 1.0 to 3.0. [probe]
2. The simulator cannot run this renderer: the simulator SDKs have no Metal 4 Swift types, no MetalIO and no MetalFX module. [SDK] Renderer code needs `#if !targetEnvironment(simulator)`. The simulator is only for menus and the connect-input screen.
3. The attached display is 60 Hz with EDR headroom 1.0. [probe] ProMotion, EDR and frame interpolation need other hardware to judge.
4. Ray tracing in render pipelines is incompatible with mesh shading. [table] We rasterise with mesh shaders and trace in compute from the G-buffer.
5. Metal 4 acceleration-structure builds and MetalFX denoised upscaling need Apple9. This is the main hardware dividing line. [table]
6. visionOS has only MetalFX spatial scaling. [SDK]
7. The tvOS 27 SDK typechecks Metal 4, all MetalFX effects and keyboard/mouse, but not the EDR layer properties. [SDK] Only a tvOS 26.0 simulator runtime is installed.

## 1. Feature matrix

Apple7 = M1/A14, Apple8 = M2/A15/A16, Apple9 = M3/M4/A17 Pro/A18. [table]

| Feature | Min | Milestone | Notes |
|---|---|---|---|
| Ocean: compute-driven waves, shoreline foam | Apple7 | M1 simple, M2 FFT | RT reflections on water in M3 |
| Metal 4 queue, command buffers, allocators | Apple7 | M1 | One allocator per frame in flight |
| Argument tables, GPU addresses | Apple7 | M1 | Bindless style |
| Residency sets, incl. `CAMetalLayer.residencySet` | Apple6 | M1 | Needed with Metal 4 |
| Metal 4 barriers | Apple7 | M1 | No automatic hazard tracking |
| `MTL4Compiler`, MSL 4.x | Apple7 | M1 | |
| MetalFX temporal upscaling | Apple7 | M1 | Anti-aliasing and performance |
| `CAMetalDisplayLink` pacing | OS | M1 | 120 Hz validated in M4 |
| Mesh and object shaders | Apple7 | M2 | Meshlet culling |
| Indirect mesh draws | Apple9 | M2 | GPU-driven culling |
| Memoryless targets, programmable blending, tile shaders | Apple4 | M2 | Light culling, on-tile G-buffer |
| Flexible render pipeline state, pipeline archives | Apple7 | M2 | Fewer shader hitches |
| Counter heaps, commit feedback | Apple7 | M2 | GPU timing, dynamic resolution |
| Ray tracing: shadows, reflections, one-bounce GI | Apple9 (Metal 4 path) | M3 | Compute only |
| MetalFX denoised upscaling | Apple9 | M3 | Replaces temporal when RT is on |
| HDR/EDR output | display | M4 | Not on tvOS via this API |
| MetalFX frame interpolation | Apple5 | M4 | Optional, off by default; adds latency |
| PHASE spatial audio | OS | M4 | M1 uses AVAudioEngine |
| Controller haptics, adaptive triggers, light | OS | M4 | Basic rumble in M1 if trivial |

Conditional or not recommended:

| Feature | Min | Notes |
|---|---|---|
| MetalIO | Apple2 | Only if load times justify it; assets are procedural |
| Placement sparse | Apple8 | Only useful for large streamed worlds or virtual shadow maps |
| Variable rasterization rate | Apple6 | visionOS foveation only |
| MTLTensor, ML encoder, MPSGraph | Apple7 | No gameplay or image need yet; optional experiment |
| MetalFX spatial | Apple3 | visionOS or fallback only |
| New MetalFX 27 options (motion vector variants, interpolator camera matrices) | OS 27 | Adopt with their effect |

Not on M4 [table]: depth-bounds testing, min/max sampler reduction, universal texture compression (Apple10); RGB formats, forward-progress guarantees (Apple11). Hi-Z needs a compute reduction.

Rule: one `RenderCapabilities` value filled from `supportsFamily`, `supportsRaytracing`, `supportsPlacementSparse` and each MetalFX descriptor's `supportsMetal4FX`. No device-name checks.

## 2. Architecture

One local package, `Packages/FullMetalKit`, one product.

| Target | Responsibility | Depends on |
|---|---|---|
| `FMShaderTypes` | C header of structs shared by Swift and MSL | none |
| `FMCore` | Contracts: input frame, world snapshot, mesh data, game events, HUD state, seeded RNG, maths | `FMShaderTypes` |
| `FMSim` | Deterministic rules, collision, AI, waves | `FMCore` |
| `FMInput` | GameController to input frame, device tracking | `FMCore` |
| `FMAssets` | Procedural meshes and level | `FMCore` |
| `FMRender` | Metal 4 renderer, MetalFX | `FMCore` |
| `FMAudio` | Synthesised sounds | `FMCore` |

The app target has `App/`, `Game/`, `Platform/`, `UI/`, `Shaders/`.

- Shaders stay in the app target; the app passes an `MTLLibrary` into `FMRender`.
- Fixed 60 Hz simulation with accumulator, capped catch-up, snapshot interpolation at display rate. Look input applied at render rate. M1 uses the main run loop; a render thread is an M2 decision.
- Data flow: input frame, sim, immutable snapshot plus events, then renderer, audio, HUD.
- Renderer M1: reverse-Z, HDR colour and motion vectors at reduced resolution, MetalFX temporal, tone map, weapon, present. UI composited after upscaling.
- Input: `GCController` extended gamepad, `GCKeyboard`, `GCMouse`. Playable means a gamepad, or keyboard and mouse; otherwise a "Connect input" screen. Losing the device pauses. Touch is for system UI and menus only.
- iPad mouse look uses `prefersPointerLocked` (the system may refuse; observe `UIPointerLockState`). iPhone pointer lock and mouse deltas are [unverified].
- Assets are procedural or original only.

## 3. Milestones

| Milestone | Outcome |
|---|---|
| M1 "First blood" | One island slice on Mac, buildable for iOS/iPadOS: move, look, shoot, three waves, win/lose/restart. Metal 4 + MetalFX temporal |
| M2 "GPU-driven" | Full island and ring, meshlets, FFT ocean, vegetation, tile-based lighting, dynamic resolution, more weapons and enemies |
| M3 "Ray traced" | RT shadows, reflections, GI, denoised upscaling, quality tiers |
| M4 "Feel" | EDR, 120 Hz, optional interpolation, PHASE, haptics, settings, saves |
| M5 "Showcase" | Placement sparse for island streaming or virtual shadow maps, an ML pass, MetalIO asset loading; each optional and measured |
| M6 "Platforms" | tvOS (needs its EDR path and an Apple9-capable Apple TV), then visionOS; store preparation |

### M1 order

```
T0 foundation
  -> T1 sim | T2 input | T3 assets | T4 renderer | T5 audio | T6 UI   (parallel)
       -> T4b water and sky -> T7 integration -> T8 MetalFX temporal -> T9 device pass
```

T1 to T6 touch disjoint files and need T0 committed first. A parallel task that needs a Shared file stops and reports. Command names are defined in section 4.

#### T0 Foundation (non-UI, sequential, uses Shared files)
- Goal: remove Core Data, CloudKit, push, `remote-notification` and the UI test target. Move the team ID to an ignored `Config/Local.xcconfig`, optionally included by `Config/Base.xcconfig`. Platforms macOS, iOS, iOS Simulator. Swift 6 mode, landscape, game category, Game Mode and controller Info.plist keys. Link the package, shader-header search path, shared scheme. Define `FMCore` and `FMShaderTypes` contracts, including ground height, water level and water/sun parameters; stub and test target per module.
- May touch: `FullMetal.xcodeproj/**` (not `xcuserdata`), `Config/**`, `Packages/FullMetalKit/**`, `FullMetal/**`, `FullMetalTests/**`, `FullMetalUITests/**` (delete), `.gitignore`, `AGENTS.md`, `CLAUDE.md`, `README.md`.
- Must not touch: anything outside `apps/FullMetal`.
- Tests: RNG determinism, maths, Swift/C struct size and stride.
- Verify: PKG_TEST, MAC_TEST, IOS_BUILD, SIM_BUILD, TEAM_CHECK; app launches without `Local.xcconfig`.

#### T1 Simulation (non-UI, parallel)
- Goal: movement over uneven ground with wall sliding and a shoreline limit, hitscan weapon with cooldown and ammo, one chasing enemy, damage, three waves, win/lose/restart.
- May touch: `Sources/FMSim/**`, `Tests/FMSimTests/**` (package).
- Must not touch: `FMCore`, `Package.swift`, other modules, app.
- Tests: determinism, no tunnelling at max speed, hitscan hits nearest and is blocked by walls and terrain, player cannot walk out to sea, wave progression, death, full reset.
- Verify: `PKG_TEST --filter FMSimTests`.

#### T2 Input (non-UI, parallel)
- Goal: device tracking, playable rule, mapping to input frames, radial dead zone and curve, pointer capture on macOS and iPadOS.
- May touch: `Sources/FMInput/**`, `Tests/FMInputTests/**`, `FullMetal/Platform/**`.
- Must not touch: `FullMetal/UI/**`, `FullMetal/Game/**`, `FMCore`, pbxproj.
- Tests: fake device source; playable truth table, dead zone, mouse deltas consumed once, disconnect pauses.
- Verify: `PKG_TEST --filter FMInputTests`, MAC_BUILD, IOS_BUILD; manual controller check in the sandboxed Mac app. A needed sandbox setting [unverified] is reported as a sequenced pbxproj change.

#### T3 Procedural assets (non-UI, parallel)
- Goal: island terrain heightfield and coastline, one wedge of the ring building (facade, atrium, courtyard), enemy, weapon and impact meshes, matching collision.
- May touch: `Sources/FMAssets/**`, `Tests/FMAssetsTests/**`.
- Must not touch: `FMCore`, `FMSim`, `FMRender`.
- Tests: index ranges, unit normals, no degenerates, winding, spawns outside colliders, deterministic.
- Verify: `PKG_TEST --filter FMAssetsTests`.

#### T4 Renderer core (non-UI, parallel)
- Goal: draw a snapshot with Metal 4 at native resolution: three frames in flight, argument tables, residency sets, barriers, sun and point lights, tone map. Write motion vectors for T8. Use a hand-written test scene.
- May touch: `Sources/FMRender/**` except `Upscaling/` and `Water/`, `Tests/FMRenderTests/**`, `FullMetal/Shaders/**` except `Water/`, `FullMetalTests/Render/**`.
- Must not touch: `FMShaderTypes`, `FMCore`, `FullMetal/Game/**`, `FullMetal/UI/**`.
- Tests: capability tiers from fake inputs; on Mac all pipelines compile, offscreen render non-black with correct depth order, zero motion for static camera, resize, 300 frames without GPU errors.
- Verify: `PKG_TEST --filter FMRenderTests`, MAC_TEST with `MTL_DEBUG_LAYER=1`, IOS_BUILD, SIM_BUILD.

#### T4b Water and sky (UI, sequential after T4)
- Goal: procedural sky and sun; simple animated waves that lap the beach, with depth-based colour, foam and wet sand. Correct motion vectors for T8.
- May touch: `Sources/FMRender/**` except `Upscaling/`, `Tests/FMRenderTests/**`, `FullMetal/Shaders/**`, `FullMetalTests/Render/**`.
- Must not touch: `FMCore`, `FMShaderTypes`, `FMSim`, `FullMetal/UI/**`, `Game/**`.
- Tests: wave height is deterministic for a given time and stays within its bounds; offscreen render shows water meeting the shore without gaps; no GPU errors.
- Verify: `PKG_TEST --filter FMRenderTests`, MAC_TEST, IOS_BUILD, screenshots at several times.

#### T5 Audio (non-UI, parallel)
- Goal: synthesised shot, hit, enemy, damage, wave and surf sounds, positioned with AVAudioEngine, driven by game events.
- May touch: `Sources/FMAudio/**`, `Tests/FMAudioTests/**`.
- Must not touch: everything else.
- Tests: offline render non-silent, unclipped, no NaN; voice limit; every event has a sound.
- Verify: `PKG_TEST --filter FMAudioTests`.

#### T6 UI, design system and icon (UI, parallel)
- Goal: title, connect-input, HUD, pause and end screens driven by HUD state from `FMCore`; controller and keyboard navigation; no touch gameplay controls.
- May touch: `FullMetal/UI/**` (tokens in `DesignTokens.swift`, Shared; components in `Components/**`), `FullMetal/Assets.xcassets/**`, `DESIGN.md`, `FullMetalTests/UI/**`.
- Must not touch: `FullMetal/App/**`, `Game/**`, `Platform/**`, the package.
- Tests: screen per app state, connect-input lists what is missing, HUD formatting.
- Verify: MAC_TEST, SIM_BUILD, screenshots at iPhone landscape, iPad and Mac sizes; contrast, Reduce Motion, VoiceOver labels.

#### T7 Integration (UI, sequential after T1 to T6)
- Goal: playable game; pause on focus loss or disconnect; "unsupported" screen in the simulator or without Metal 4.
- May touch: `FullMetal/App/**`, `FullMetal/Game/**`, `FullMetalTests/Game/**`, `README.md`.
- Must not touch: package sources, `FullMetal/UI/**`, `FullMetal/Shaders/**`.
- Tests: accumulator steps and cap, app state machine, scripted headless session reaches win and lose.
- Verify: all commands, plus manual play on Mac with keyboard and mouse and with a controller, including unplug and reconnect.

#### T8 MetalFX temporal (UI, sequential after T7)
- Goal: jittered rendering at about 67% scale with temporal upscaling, history reset on restart or resize, native fallback, debug toggle.
- May touch: `Sources/FMRender/**`, `Tests/FMRenderTests/**`, `FullMetal/Shaders/**`, `FullMetalTests/Render/**`.
- Must not touch: `FMCore`, `FMSim`, `FullMetal/UI/**`. If the toggle needs `Game/**`, stop and report.
- Tests: jitter sequence, scale clamped to device range, output size, static convergence, history reset.
- Verify: MAC_TEST, native vs upscaled screenshots, ghosting check, GPU time. Target steady 60 fps on the M4 Mac.

#### T9 Device pass (non-UI, sequential, needs the user)
- Goal: run on a physical iPhone or iPad with a controller, and iPad with keyboard and mouse.
- May touch: `README.md` results only, no device names or identifiers.
- Must not touch: source files; fixes become new tasks.
- Verify: frame rate, pointer lock, iPhone mouse behaviour, thermals.

M1 is done when T7 and T8 pass on the Mac. iOS is "builds, not verified on device" until T9.

## 4. Proposed `AGENTS.md`

````markdown
# FullMetal: agent instructions

First-person shooter for Apple platforms using Metal 4 and MetalFX. See `docs/PLAN.md`.

## Build and test
Run from `apps/FullMetal`. Xcode 27.1, OS 27.0 targets.
- PKG_TEST: `timeout 300 swift test --package-path Packages/FullMetalKit`
- MAC_BUILD: `timeout 600 xcodebuild -project FullMetal.xcodeproj -scheme FullMetal -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData build`
- MAC_TEST: same as MAC_BUILD, with `test` instead of `build`
- IOS_BUILD: `timeout 600 xcodebuild -project FullMetal.xcodeproj -scheme FullMetal -destination 'generic/platform=iOS' -derivedDataPath DerivedData CODE_SIGNING_ALLOWED=NO build`
- SIM_BUILD: same as IOS_BUILD, with `'generic/platform=iOS Simulator'`
- LINT: `timeout 120 swift format lint --strict -r FullMetal FullMetalTests Packages/FullMetalKit/Sources Packages/FullMetalKit/Tests`
- TEAM_CHECK (must print nothing): `git grep --cached -lE 'DEVELOPMENT_TEAM = "?[A-Z0-9]{10}' -- .`
- GPU debugging: `gpucapture`, `gpudebug`, `metalperftrace`, `xcrun xctrace`

## Rules that are easy to break
- The simulator has no Metal 4 or MetalFX. Guard with `#if !targetEnvironment(simulator)`; never report rendering as verified there.
- Check features through `RenderCapabilities`, never by device name.
- Metal 4 does not track hazards: every new pass states its barriers and residency.
- No ray tracing inside mesh-shader pipelines; trace in compute.
- `FMSim` is deterministic: no wall clock, no unseeded randomness, no UI or Metal imports.
- No touch gameplay controls.
- Assets are procedural or original. No third-party IP.

## Shared files (one task at a time)
- `FullMetal.xcodeproj/project.pbxproj` and the shared scheme
- `Config/Base.xcconfig`, `FullMetal/Info.plist`
- `Packages/FullMetalKit/Package.swift`
- `Packages/FullMetalKit/Sources/FMCore/**`
- `Packages/FullMetalKit/Sources/FMShaderTypes/**`
- `FullMetal/UI/DesignTokens.swift`

## Protected paths (user only)
- `Config/Local.xcconfig` (team ID, ignored by git)
- `**/*.entitlements`

## Guardrails
- Commit subjects start with `FullMetal: `. No push or merge to `main` without the user's say-so.
- Never commit or print team IDs, device names or identifiers, `xcuserdata`, keys or profiles.
- No new dependency without approval.
- Edit only the files a task lists; otherwise stop and report.
- Each worktree uses its own `DerivedData`. Every build has a timeout.
- State which platforms were actually verified.
````

`.gitignore`: `.DS_Store`, `DerivedData/`, `build/`, `.build/`, `xcuserdata/`, `*.xcuserstate`, `Config/Local.xcconfig`, `*.gputrace`, `.claude/settings.local.json`.

Checked: Xcode 27.1, Swift 6.4, Metal toolchain, `swift-format`, `timeout` and GPU tools are installed; `xcodebuild` lists the `FullMetal` scheme and its macOS and iOS destinations. The build, test and lint commands have not been run; T0 must prove them. Picking a team in Xcode writes it back into the pbxproj, so run TEAM_CHECK before each commit.

Note for T0: the template's entitlements file is a Protected path under this proposal, so removing the CloudKit and push entitlements needs the user's approval as part of T0.

## 5. Still open

1. Test devices: is there a 120 Hz/XDR iPad or iPhone, a controller, and a mouse for iPad? Without them EDR, ProMotion, frame interpolation and iOS input stay unverified.
2. Enemies: rogue machines, unless you want something else.
3. OS floor: keep 27.0 unless you object.
4. Multiplayer: single-player only unless you say now; adding it later changes the simulation design.

Release risk: App Review's position on an iOS game that requires a controller or keyboard and mouse is [unverified]. Check before M6.

## 6. Integration notes (from task and review reports)

For T4b:
- Keep `makePassDescriptor` in mind: depth is always attached, so do not sample `targets.depth` in the same pass.
- Narrow the shared queue barrier (`beforeStages` fragment by default; a pass opts in to vertex).
- Keep a `needsHistoryReset` flag until commit, so a throwing frame does not lose a resize reset.
- `Renderer.draw` should check the drawable pixel format like `render(_:into:)` does.
- Sunlit ground looks washed out; tune exposure or albedo.

For T7:
- Input: call `PlatformInput.makeInputSource()` once; `poll` every frame on every screen; capture the pointer on entering `.playing`, release on leaving, and again on each resume. One Escape sets both `pause` and `menu = [.back]`: choose fields by the screen shown before the frame and drop `menu` while playing. Send `focusLost`; send `pointerLockLost` only for locked to unavailable.
- Audio: deliver match-end events before pausing and delay the pause about 1.5 s; old tails can carry into a new match; `init` returns at once and starts the engine in the background.
- UI: ignore select for about 0.5 s on the end screen and clear held input. `GameOverlayView` takes `selection: $selection` (a binding) and resets it itself; keep the overlay mounted in every state, including `.playing`; do not handle menu commands in the same pass that opened the screen; never call `reset()`.
- Sim: `Simulation.init` takes about 1.8 s in Debug. Create it once, off the main thread, and use `reset` for restarts.
- Tests on this Mac: sandboxed launches can hang in sandbox setup when signed and ad-hoc builds share the app container. If MAC_TEST hangs before connecting, run it with `ENABLE_APP_SANDBOX=NO` and say so.
- Renderer: a GPU error is permanent (stop drawing when backgrounded, or recreate); check facade glass from inside the atrium; live resize may stutter; guard uses with `#if !targetEnvironment(simulator)`.
- Sim: apply only un-stepped look at render rate; Debug builds may hitch from pathfinding.
- Not yet shown: weapon clipping into walls, spawn/dying animation, muzzle flash.

For T8:
- The renderer has no `MTLFence` seam for the MetalFX scaler. Add one: the last scene pass updates it; tone map and the next frame's geometry pass wait on it.
- MetalFX `jitterOffset` is the negated `jitter`. Keep a convergence test and a `resetHistory` test.
- Glass writes no depth or motion; check for ghosting.

After T7 (merged; a full live match and manual play on the Mac are still unverified):
- `halt()` on rendering failure is only partly covered by tests; `RenderLoop` attach, detach and rebuild are untested.
- iPhone will stay at 60 Hz without `CADisableMinimumFrameDurationOnPhone` in `Info.plist` (M4 milestone).
- Decide before release: iOS build warns that all interface orientations must be supported unless the app requires full screen.

After T8 (merged; verified offscreen on the Mac only):
- Open decision: temporal upscaling is the default (`FMCore/Rendering.swift`) but costs more GPU time than native with today's shading (about 1.5 to 2.4 ms native against 2.9 to 3.4 ms upscaled at 1080p). It gives smoother edges. At 3456 wide it misses the 8.3 ms budget for 120 fps in the views measured; 60 fps holds.
- Every new drawable size builds a scaler on the main thread (about 52 ms), so dragging a window edge stutters. Draw without the scaler until the size settles.
- GPU validation: the command buffer is renewed on resize to avoid an Apple validation-layer crash; keep that.
- The scaler creation failure path has no test.
- Autoplay screenshots render natively; its benchmark now measures upscaled rendering, so earlier timings do not compare.
- Debug toggle: `-FMUpscaling native|temporal`, read at launch.

After the full ring (merged; no manual play yet), minor review findings:
- No tests for frustum culling, light selection or instanced batching.
- Enemies can appear in plain sight from 12 m; preferring hidden or behind-the-player spawns is a design choice for the user.
- Shots can pass through wedge-shaped gaps near the outer edge of the deck colliders (`RingBuilding.arcColliders` sizes boxes at the mean radius).
- Debug only: `NavigationGrid.setGoal` rebuilds a collider grid and can hitch.
- Collision candidates are gathered once per pass with a 1 m margin (theoretical miss).
- From height the sea shows regular concentric bands.

For T9 (needs hardware):
- Check the scaler's colour, depth and motion texture usage requirements on iOS.
- Whether a MacBook trackpad appears as a `GCMouse`; mouse Y direction; controllers under the Mac sandbox; iPad pointer lock.

## 7. Round 2: playtest notes (approved)

Asked for: weapon bob; game colours in CMYK where possible; a space-bending distortion when a robot's power cell explodes; access to the upper floors and roof.

Findings
- Two upper storeys and a roof exist as solid slabs (tops at y 7.4, 11.2, 15.0; ground 2.4). They have no stairs, interiors or balcony doors; rails have no colliders.
- The sim is single-level: feet sit on the terrain, no falling or stepping, one navigation node per (x, z).
- A destroyed robot stands for 1 s and vanishes. The last kill's blast would never show, because the sim stops on the end screen.
- Screens, framebuffers and lighting are RGB. CMYK means ink-defined colours and limiting the final picture to the ink range, using the system Generic CMYK profile. Do not just round-trip RGB through CMYK: it dulls more than needed.

Design
- Stairs in all four atria (smooth slope in the sim, drawn treads). No new input.
- A `Slab` type (convex prism, planar top) for decks, stairs and bridges; also closes the deck collider gaps.
- Distortion in the tone-map pass, after MetalFX, depth-aware; up to 8 at once; flash and debris; no full-screen flash.
- Weapon bob in `FrameHistory`, presentation only. Reduce Motion turns off bob and distortion.

Tasks: T10 contracts, then T11 sim, T12 building and T13 bob and explosions in parallel (merge T11 before T12), then T14 integration and T15 CMYK in parallel, then a final check.

| Task | UI | May touch |
|---|---|---|
| T10 contracts (Shared) | no | `FMCore/**`, `FMShaderTypes/**`, `Tests/FMCoreTests/**` |
| T11 multi-level sim | no | `FMSim/**`, `Tests/FMSimTests/**`, `FullMetalTests/Game/IslandPathTests.swift` |
| T12 stairs, floors, roof | yes | `FMAssets/**` except `Materials.swift`, `Tests/FMAssetsTests/**` |
| T13 bob and explosions | yes | `FMRender/**`, `Tests/FMRenderTests/**`, `FullMetal/Shaders/**`, `FullMetalTests/Render/**` |
| T14 integration | yes | `FullMetal/App/**`, `FullMetal/Game/**`, `FullMetalTests/Game/**`, `README.md`, `docs/PLAN.md` |
| T15 CMYK (Shared) | yes | `FMCore/**`, `FMAssets` colours, `FMRender/**`, shaders, `DesignTokens.swift`, `UI/Components/**`, `DESIGN.md`, asset catalogue, `FullMetalTests/UI/**` |

Load budget: `Simulation.init` at most 220 ms Release and 6.5 s Debug (now 135 ms and 4.3 s).

Decided by the user: CMYK applies to both the palette and a final filter, and "it should pop" (keep the picture vivid; use the most saturated ink colours and contrast, not a flat RGB to CMYK round trip). Robots follow the player upstairs. The player can drop off balconies and the roof through rail gaps, with no fall damage.

### Round 2 notes (2026-12-28, all merged into `fullmetal/initial`)

Done: stairs, upper floors, roof and drops; robots follow upstairs; weapon bob; blast distortion and debris; ink palette plus ink-range filter; Reduce Motion; the end screen waits for the last blast and for a falling player.

Verified on the merged tree: package tests, Mac tests (unsandboxed, ad-hoc signed), iOS build, lint, team check. Not verified: manual play of this build, anything on an iOS device, live frame pacing upstairs and during blasts.

For the user to decide after playing
- Blast distortion strength (heavy colour fringing, bends glazing).
- Upstairs and on the roof, spawns are always in view.
- The menu blue is now cyan-blue (ink 90 40 0 0); `100 55 0 0` is the closest alternative.

Minor, open
- Some debris pieces (about 0.3%) snap up onto a stair or deck by up to 0.32 m.
- Debris passes through rails, glass and walls.
- The end screen's wait for landing has no upper limit.
- `Conventions.swift` comment on post-match stepping does not mention the landing wait.
- Robots route over steps up to 0.30 m; the player climbs 0.35 m.

Next, asked about, not yet approved: Apple TV 4K (3rd generation, A15) support. It needs tvOS in the package and target, a layered icon, audio and Menu button handling, and the Apple TV on tvOS 27. The M3 ray tracing path needs Apple9, so this device would need a fallback lighting path.
