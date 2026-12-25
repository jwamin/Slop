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

## Layout
- `Packages/FullMetalKit`: `FMShaderTypes` (structs shared with MSL), `FMCore` (contracts; read
  `Conventions.swift` first), `FMSim`, `FMInput`, `FMAssets`, `FMRender`, `FMAudio`.
- `FullMetal/`: app target (`App/`, `Game/`, `Platform/`, `UI/`, `Shaders/`).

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
- Commit subjects start with `FullMetal: `.
- No Claude or AI attribution in commit messages (a hook enforces it).
- No push or merge to `main` without the user's say-so.
- Never commit or print team IDs, device names or identifiers, `xcuserdata`, keys or profiles.
- No new dependency without approval.
- Edit only the files a task lists; otherwise stop and report.
- Each worktree uses its own `DerivedData`. Every build has a timeout.
- State which platforms were actually verified.
