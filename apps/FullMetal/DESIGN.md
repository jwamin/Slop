# FullMetal design system

Retrofuturist: bright flat colour blocks, very large rounded type, thick outlines, hard shadows.
Values live in `FullMetal/UI/DesignTokens.swift`; views use only those. There is one look, the
same in light and dark mode, because the interface sits on the game world.

## Colour

| Token | Hex | Use |
|---|---|---|
| `navy` | #14213D | All text on light blocks, outlines, shadows, pause scrim |
| `cream` | #FFF4DC | Default block, crosshair |
| `sunny` | #FFC629 | Selected button, Paused, reloading, ring of the mark |
| `tomato` | #FF6B52 | Danger: low health, lost, damage arrow, hit marker |
| `electric` | #1F4FD8 | Sky, meters, icon background, accent colour |
| `mint` | #7FE0B8 | Good: won, device requirement met |
| `tangerine` | #FF8A1F | Sun |

Text is `navy` on cream, sunny, tomato, mint or tangerine (all at least 4.5:1, tested). Meters are
`electric`. A disabled button keeps full contrast and shows a lock and no shadow. Never put
text straight on the world or on the island backdrop; give it a block. Colour is never the only
signal: pair it with a word, symbol or shape.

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
It has an outline but no shadow, which notched at the gaps; the outline is
dropped at 32 pixels and under. The Swift view is the master; export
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
