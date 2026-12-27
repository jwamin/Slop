# FullMetal design system

Retrofuturist: bright flat colour blocks, very large rounded type, thick outlines, hard shadows.
Values live in `FullMetal/UI/DesignTokens.swift`; views use only those. There is one look, the
same in light and dark mode, because the interface sits on the game world.

## Colour

Every colour in the game is a mixture of process inks (CMYK, percent), seen through the system's
Generic CMYK profile, relative colorimetric, so paper is white. Author colours with FMCore's
`InkColor`; never write an RGB value, and never get inks by converting an RGB colour (that
round trip dulls it: pure red comes back as 220, 76, 48, where solid magenta and yellow give
216, 35, 42). The files and framebuffers are sRGB; the hex below is the converted result.

| Token | C M Y K | sRGB | Use |
|---|---|---|---|
| `navy` | 100 90 30 55 | #0D142C | All text on light blocks, outlines, shadows, pause scrim |
| `cream` | 0 3 18 0 | #FFF4D1 | Default block, crosshair |
| `sunny` | 0 16 100 0 | #FBCE20 | Selected button, Paused, reloading, ring of the mark |
| `tomato` | 0 80 80 0 | #E05541 | Danger: low health, lost, damage arrow, hit marker |
| `electric` | 90 40 0 0 | #0076B0 | Sky, meters, icon background, accent colour |
| `mint` | 52 0 40 0 | #76C1A1 | Good: won, device requirement met |
| `tangerine` | 0 55 100 0 | #E9822C | Sun |

Text is `navy` on cream, sunny, tomato, mint or tangerine (all at least 4.5:1, tested). Meters are
`electric` (at least 3:1 on cream, tested). A disabled button keeps full contrast and shows a lock
and no shadow. Never put text straight on the world or on the island backdrop; give it a block.
Colour is never the only signal: pair it with a word, symbol or shape.

### The world

- Materials (`FMAssets/Materials.swift`), sky, water and lights are `InkColor`s; a glow or light
  is an ink times a brightness. Shader colour constants are at the top of `FMCommon.h`, each with
  its inks, and a test checks them.
- The sand shader scales its inks by two plain factors, which are light on grains rather than
  colours of their own: (0.93, 0.87, 0.78) on all sand, and (0.48, 0.45, 0.42) where it is wet.
- The last pass grades the picture (saturation 1.18, contrast 0.22, in `ToneMap.metal`) and then
  looks each pixel up in `InkTable`: a colour the inks can show is unchanged; any other becomes
  the nearest ink colour of the same hue. So bright neons (cyan glows above all) show deeper.
- The interface is drawn over the game with ink colours directly and skips the table.

## Type, space, shape, motion

- Text: `hero` 72, `title` 44, `heading` 28, `body` 17, `label` 15, system rounded, via
  `.textRole(_:)`, which follows Dynamic Type. The HUD stops growing at Accessibility 1.
- Space: 4, 8, 16, 24, 32, 48 (`Space`). Radii: 8 small, 24 large. Outline 3 (6 marks the
  selection at accessibility text sizes), shadow offset 6.
- Scale: one `InterfaceScale`, `min(height / 800, width / 600)` clamped to 1...2. Every length
  goes through it: `@Environment(\.interfaceScale) private var scaled`, then `scaled(Space.x2)`.
  `.block` and `.textRole` apply it themselves.
- Accessibility text sizes: menus stack and scroll to the selection, buttons drop their arrows,
  icons stack over text.
- Targets are at least 48 high. Windows under 500 high use the compact layout.
- Motion: 0.15 s ease and a 1.05 scale on the selected button, both off with Reduce Motion.
  Hit marker 0.2 s; damage arrow fades over 1 s.

## Components (`FullMetal/UI/Components`)

`.block(_:)` for any panel; `HeaderBlock` for screen titles; `MenuList` and `MenuButton` for
choices; `MenuScaffold` to fit a menu to the window; `DevicePanel` for missing input;
`IslandBackdrop` behind full-screen menus; `ControlsCard` for the bindings of the device in use
(keep it in step with `FMInput`); `HintBlock` for one line of help; `Sight` and `DamageArrow` in the HUD; `RingMark`.

## Icon

`RingMark`, the ring building as a gun sight, on `electric` (dark: `navy`; tinted: greys).
It has an outline but no shadow, which notched at the gaps. At 32 pixels
and under the outline is dropped and the dot is `cream`. The Swift view is the master; export
the PNGs by running the tests with `TEST_RUNNER_FM_SCREENSHOTS=1` set, then copy `icon-*.png`
from the printed folder into `AppIcon.appiconset`.

## Wiring

`GameOverlayView(screen:devices:hud:selection:perform:)` draws every screen over the world.

- The owner stores one `MenuSelection` and passes it as a `Binding`. For each `MenuCommand`
  it calls `selection.handle(_:on:devices:)` and sends any returned `MenuAction` to `AppState`.
- The view calls `selection.reset()` itself whenever `screen` or `devices.isPlayable` changes.
  Keep it in the hierarchy in every state, including `.playing`, or those changes are missed.
  Do not process a menu command in the same pass as the change that opened the screen.
- `.back` on pause returns `.resume`; if the same button also sets `InputFrame.pause`, act on
  only one of them.
