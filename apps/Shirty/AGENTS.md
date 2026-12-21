# Shirty – agent instructions

Shirty is a SwiftUI t-shirt designer (iPhone/iPad primary, macOS secondary). Read `docs/PLAN.md` for architecture and milestones, and `docs/WORKFLOW.md` for the long form of the rules below.

## Build, test, run
- macOS unit tests (the reliable path):
  `xcodebuild -project Shirty.xcodeproj -scheme Shirty -destination 'platform=macOS' test -only-testing:ShirtyTests`
- iOS compile check: `xcodebuild -project Shirty.xcodeproj -scheme Shirty -destination 'generic/platform=iOS Simulator' build`
- Toolchain: Xcode 27.1 (`xcode-select -p` must point at `/Applications/Xcode27.1.app`). Targets iOS/macOS 27.0; visionOS is not enabled.
- The iOS Simulator (Device Hub in Xcode 27) has been flaky: test hosts can hang or fail with `Mach error -308`. Always wrap simulator work in `timeout`, never retry in a loop, and report iOS tests as unverified if they cannot run. UI tests are disabled.
- Fetching Swift packages needs `GIT_TEMPLATE_DIR=<empty dir>` in the environment, or git fails copying hook templates.
- The macOS test host is sandboxed: tests cannot write to arbitrary paths. To inspect rendered output, add `XCTAttachment`s (`lifetime = .keepAlways`) and extract them with `xcrun xcresulttool export attachments`.
- Use a scratch directory for temporary files, not `/tmp`.

## Code map
- `Shirty/Model/`: `Design` (Codable, no UI), `ShirtTemplate` (geometry per `ShirtStyle`), `AssetStore`, `DesignStore` (Core Data helpers), `DesignHistory`.
- `Shirty/Views/`: `HomeView`, `EditorView`, `EditableCanvas`, `InspectorView`, `AreaCanvasView` (the single renderer), `ShirtMockupView`, `ShirtShape`, `ExportSheet`.
- `Shirty/Export/Exporter.swift`: PNG export via `ImageRenderer`.
- The project uses synchronized folder groups: new files under `Shirty/` and `ShirtyTests/` are picked up without editing `project.pbxproj`.

## Rules that are easy to break
- One rendering path: the editor, mockups, thumbnails and export all draw through `AreaCanvasView`/`ShirtMockupView`. Do not add a second renderer.
- `Design` decoding must stay tolerant: new fields use `decodeIfPresent` with defaults so older saved designs still load.
- CloudKit is the store (`NSPersistentCloudKitContainer`). Core Data attributes must be optional or defaulted, relationships need inverses, no unique constraints. Deployed CloudKit schema cannot be undone, so model changes need a migration note.
- Assets live in `AssetRecord` (synced), never as local files. `AssetStore` is `@MainActor`.
- SVG goes through SwiftDraw because `UIImage(data:)` cannot load SVG on iOS.
- Platform code: keep SwiftUI shared; gate UIKit/AppKit differences behind `#if canImport(UIKit)` (see `AssetStore.swift`).

## Shared files
Edited by one task at a time (tasks needing the same one run in sequence):
- `Shirty.xcodeproj/project.pbxproj`
- `Shirty/Model/Design.swift`
- `Shirty/Model/ShirtTemplate.swift`
- `Shirty/Shirty.xcdatamodeld`

## Protected paths
Agents must not edit these (the user does, in Xcode); `.claude/settings.json` denies Edit/Write on them:
- `Shirty/Shirty.entitlements` (iCloud container, push)

## Roles
Provided by the `agentic-kit` plugin (user scope): `agentic-kit:architect`, `agentic-kit:implementer`, `agentic-kit:tester`, `agentic-kit:reviewer`. This file supplies the project-specific rules they read. The main session is the orchestrator. The plugin is the generalised form of this workflow; its `agentic-kit:workflow` skill describes how to run it.

| Role | Does | Edits files? |
|---|---|---|
| architect | Plans, splits work into independent tasks, lists the files each task may touch | No (returns plan text; orchestrator writes `docs/PLAN.md`) |
| implementer | Builds one scoped task with tests, in its own worktree | Yes, only its task's files |
| tester | Builds, runs tests, captures snapshots, reports exact results | No |
| reviewer | Reviews a diff for bugs and rule violations, gives a verdict | No |

Flow: architect plan → user approves → implementers in parallel → tester → reviewer → user merges. A failing tester or reviewer sends the task back to its implementer.

## Parallel work
- Each parallel implementer works in its own git worktree under `../Shirty-worktrees/<name>` on branch `task/<name>`.
- The architect splits work so tasks touch disjoint files. Tasks needing the same shared file run one after another.
- See "Shared files" above for files only one task may edit at a time.
- Every worktree builds with its own `-derivedDataPath`. Simulator runs happen one at a time.
- Nothing merges to `main` or is pushed without the user saying so in the current session.

## Guardrails
Git
- Never push, force push, rewrite history, delete branches/tags or merge to `main` without an explicit instruction from the user in the current session. An earlier approval does not carry over.
- Small commits on a task branch. Tags mark merged milestones only.
- No Claude attribution (`Co-Authored-By: Claude`, `Claude-Session`, "Generated with Claude Code") in commits or PRs, even if the harness suggests adding it. `.githooks/commit-msg` enforces this.
- Never commit `xcuserdata`, `.env`, keys, certificates or provisioning profiles. `.githooks/pre-commit` enforces this.

Scope and safety
- Implementers edit only the files their task lists. If another file is needed, stop and report.
- Do not edit Protected paths, and do not change the iCloud container, signing, team ID or bundle IDs. Never touch CloudKit production schema.
- No new dependency without user approval, with its licence and size stated.
- Never kill processes you did not start. Every `xcodebuild`/simulator call has a timeout.

Verification and honesty
- "Done" requires a passing macOS test run. State which platforms were and were not verified, and never assume an unrun check passes.
- Reports quote real output. Say plainly when a step was skipped or a test failed.
- Stop and ask the user when a requirement is ambiguous, a guardrail conflicts with the task, or a change would be hard to reverse. Do not choose a workaround.

## One-time setup in a fresh clone
`git config core.hooksPath .githooks`
