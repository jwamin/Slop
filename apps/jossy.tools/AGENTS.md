# AGENTS.md — jossy.tools

Instructions for coding agents (Claude Code and others) working in this repo. Read this first, then `docs/SPEC.md`, which is the source of truth for product behaviour.

## What this is

**jossy.tools** is a personal Apple-platform app with small, playful AI helpers for executive function and communication. The mascot is **Tinker**, a raccoon with an oversized tool belt. It's inspired by the *concept* of goblin.tools, but this is an original app. Don't copy goblin.tools' name, copy text, art, prompts or visual design.

## Decisions already made (don't reopen without the owner)

| Topic | Decision |
|---|---|
| Audience | Personal tool for one user. No accounts, backend, analytics or App Store work |
| Platforms | iOS, iPadOS and macOS **26+**, one SwiftUI multiplatform target. visionOS dropped for now (2026-11-21) |
| AI | **Hybrid**: Apple Foundation Models on-device by default, Claude API for harder jobs, routed by `EngineRouter` (SPEC §6.2) |
| Claude access | Direct HTTPS calls from the app with a user-supplied API key stored in the Keychain. A Claude Pro subscription can't be used for this |
| Claude model | Configurable. Default `claude-opus-5-5`; `claude-haiku-5-5` offered as the cheaper choice. Never hard-code a dated model ID |
| Persistence | **Core Data** with `NSPersistentCloudKitContainer` (CloudKit private database). Replaces SwiftData (2026-11-21) |
| MVP tools | Breakdown, Tone Rewriter, Tone Reader |
| Phase 2 tools | Brain Dump → Tasks, Time Estimate, Explainer |
| Tone | Playful and quirky, with a **calm mode** that turns it all off |

## Current status

- 2026-11-21: Spec written (`docs/SPEC.md`).
- 2026-11-21: M0 skeleton in place: builds for iOS and macOS, unit tests pass on macOS. The iCloud container isn't chosen yet (see SPEC §13), so sync is untested.
- **Next milestone: M1, the AI engine** (SPEC §12).
- Keep the table below updated as milestones complete.

| Milestone | Status |
|---|---|
| M0 Skeleton | code done; CloudKit container + on-device sync check outstanding |
| M1 AI engine | not started |
| M2 Breakdown | not started |
| M3 Tone tools | not started |
| M4 Share extension + App Intents | not started |
| M5 Polish | not started |
| M6 Phase 2 tools | not started |
| M7 Widgets / Live Activity / nudges | not started |

## Environment constraints

- The owner sometimes works from **Fedora Linux**, where Xcode isn't available. There you can write and edit Swift, but you **can't build, run or test**. Say clearly that code is unverified, and leave the build to a Mac session.
- On a Mac, build with `xcodebuild` (or Xcode) and run the unit tests before calling a milestone done.
- Create the Xcode project on a Mac. Don't hand-write `.pbxproj` files. The project uses folder-synchronised groups, so new files under `jossy.tools/` are picked up automatically.
- Xcode on the owner's Mac isn't the selected developer dir; prefix commands with `DEVELOPER_DIR=/Applications/Xcode27.1.app/Contents/Developer`. Run unit tests on `platform=macOS`.

## Architecture rules

- Feature code lives in `Features/<Tool>/`; shared code in `Core/` (layout in SPEC §11).
- **All AI calls go through the `AIEngine` protocol and `EngineRouter`.** Views never call `URLSession` or `LanguageModelSession` directly.
- **Structured output only.** Every tool's result is a Swift struct: `@Generable` for Foundation Models, with a matching JSON schema sent to Claude through `output_config.format`. Never parse free text.
- Prompts are resource files in `Core/Prompts/<tool>.md`, not string literals in Swift.
- Claude client (no official Swift SDK, so use raw HTTP):
  - `POST https://api.anthropic.com/v1/messages` with headers `x-api-key` and `anthropic-version`.
  - Keep the version string and the model IDs in a single config file.
  - Set effort with `output_config.effort`. Don't send `temperature`, `budget_tokens` or assistant prefill; current models reject them.
  - Check `stop_reason` before reading content, and handle `refusal` gracefully.
  - Retry 429 and 5xx at most twice with backoff.
  - Before changing any request shape, check the current Claude API docs (the `claude-api` skill in Claude Code).
- On-device: check `SystemLanguageModel.default.availability` and degrade gracefully. Keep prompts short.
- Core Data model (`Core/Data/jossy_tools.xcdatamodeld`) must stay CloudKit-compatible: every attribute optional or with a default, no unique constraints, every relationship optional with an inverse, no ordered relationships. `DataModelTests.modelIsCloudKitCompatible` enforces this.
- Entity classes are hand-written in `Core/Data/Entities.swift` (codegen Manual/None) and marked `nonisolated`. Containers share `PersistenceController.model`; never load the model twice.
- Model changes after first sync need a new model version (lightweight migration) and a CloudKit schema push.
- The API key exists only in the Keychain. Never log it, persist it in Core Data, or include it in fixtures or tests.

## Code style

- Swift 6 with strict concurrency, `async/await`, and `@Observable` view models.
- Small views; previews for every view, using `PersistenceController.preview` (in-memory, CloudKit off) and, from M1, a `MockEngine`.
- No third-party dependencies without asking the owner.
- Accessibility is part of "done": Dynamic Type, VoiceOver labels, Reduce Motion respected, contrast checked.
- Tinker's copy (loading lines, errors, celebrations) lives in `Core/Design/`, never scattered through views. Calm mode must have a plain alternative for each string.

## Testing

- Unit tests cover `EngineRouter` decisions, schema encoding and decoding, and the data model.
- `Tests/PromptEvals/`: fixed inputs with *property* checks (e.g. Breakdown at spice 1 returns 3–5 steps, every step starts with a verb). These call real engines; run them by hand, not in CI, because they cost money.
- Use `MockEngine` everywhere else. Tests must never need an API key.

## Working agreements

- Work one milestone at a time, and update the status table above when one is finished.
- If a change alters product behaviour, update `docs/SPEC.md` in the same change.
- Record new decisions in the "Decisions already made" table with the date.
- Ask the owner before anything that costs money, publishes anything, or changes a decision above.
- Open questions are tracked in SPEC §13. Don't silently decide them; propose an answer and ask.
