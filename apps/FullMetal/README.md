# FullMetal

A first-person shooter for Mac, iPhone and iPad using Metal 4 and MetalFX. Early development: three
waves of enemies on a round island, where a closed ring building with a glass atrium at each quarter
surrounds a garden with a pond, a glass pavilion, orchards and groves.

Stairs in each atrium lead to two upper floors and the roof, with bridges across the atria. Enemies
appear on every floor and follow you up and down the stairs. You can drop off a balcony or the roof
through the gaps in the rails, without taking damage; enemies do not.

A destroyed robot stands for a second, its power cell glows as it overloads in the last tenth of
it, and then it explodes, bending the view around it. The last one of a match is shown before the
end screen. The system's Reduce Motion setting turns off that distortion and the weapon's sway
while walking.

Needs Xcode 27.1 and OS 27. Playing needs a game controller, or a keyboard and mouse. The
Simulator and devices without Metal 4 only show an "unsupported" screen.

## Run on a Mac

Open `FullMetal.xcodeproj`, choose the `FullMetal` scheme and My Mac, and run. Or from this
directory:

```sh
xcodebuild -project FullMetal.xcodeproj -scheme FullMetal -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath DerivedData build
open DerivedData/Build/Products/Debug/FullMetal.app
```

To sign for a device, create `Config/Local.xcconfig` (ignored by git) and set `DEVELOPMENT_TEAM`
there.

## Controls

| Action | Controller | Keyboard and mouse |
|---|---|---|
| Move | Left stick | WASD or arrows |
| Look | Right stick | Mouse |
| Fire | Right trigger or shoulder | Left button |
| Reload | Left face button | R |
| Sprint | Left shoulder or stick click | Shift |
| Pause | Menu button | Escape or P |
| Menus | D-pad or stick, bottom and right buttons | Arrows, Return or Space, Escape |

The game also pauses when it loses focus or a device in use disconnects.

## Debug launch arguments (Debug builds)

- `-FMMute`: run without the audio engine.
- `-FMAutoplay <directory>` (Mac): a script wins one match and loses another, writes screenshots
  and timings to the directory, then quits. The screenshots include each floor, the stairs, the
  roof and explosions; the timings include frames rendered offscreen indoors and on the roof, with
  and without explosions. Screenshots are the renderer's offscreen output (with the interface drawn
  over those of the match), not a capture of the window.

```sh
open -n DerivedData/Build/Products/Debug/FullMetal.app --args -FMAutoplay /tmp/fm-run -FMMute
```

The directory must be writable by the app, so build with `ENABLE_APP_SANDBOX=NO` for this.

## Development

Build, test and lint commands are in `AGENTS.md`; the plan is in `docs/PLAN.md`. If Mac tests hang
before connecting (the app sandbox blocking on a container shared by differently signed builds),
add `ENABLE_APP_SANDBOX=NO DEVELOPMENT_TEAM= CODE_SIGN_IDENTITY=-`.
