# jossy.tools 🦝🔧

Small, playful AI helpers for the bits of life that are harder than they should be: breaking tasks down, working out what a message *really* means, and saying things in the right tone.

Your guide is **Tinker**, a scruffy raccoon with a tool belt far too big for them, who rummages through the mess and finds the useful bits.

> **Status:** M0 skeleton. The app shell, settings, storage and API key storage are in; the AI tools aren't yet. See [Roadmap](#roadmap).

## Tools

| Tool | What it does | Phase |
|---|---|---|
| **Breakdown** | Splits a task into steps, and any step into smaller steps. Adjustable "spice level" for how fine-grained | MVP |
| **Tone Rewriter** | Rewrites text to be more formal, casual, kind, direct, simple or short | MVP |
| **Tone Reader** | Explains how a message probably comes across, and why | MVP |
| **Brain Dump → Tasks** | Turns a ramble into a tidy task list | 2 |
| **Time Estimate** | Gives a realistic time range for a task or list | 2 |
| **Explainer** | Explains anything, from "like I'm 5" to expert | 2 |

There's also a **calm mode** for days when the jokes and confetti are too much.

## How it works

- **Apple only:** iPhone, iPad and Mac, built in SwiftUI. Requires iOS/iPadOS/macOS 26 or later.
- **Hybrid AI:**
  - Apple's on-device Foundation Models handle most jobs. They're free, private and work offline.
  - The **Claude API** takes over for harder ones, such as nuanced tone reading, long brain dumps, or anything where you tap "think harder".
  - Each result shows which engine answered.
- **Your data stays yours:** lists and history sync through your own iCloud. There's no server of our own and no analytics.

## Requirements

- A Mac with **Xcode 26** to build.
- An Apple device running a 26.x OS. On-device AI needs Apple Intelligence to be available and turned on.
- *(Optional)* A **Claude API key** from the [Claude Console](https://platform.claude.com). This is separate from a Claude Pro subscription and billed per use; it costs pennies for personal use. You paste it into Settings, and it's stored in your Keychain.
- *(For iCloud sync)* A paid Apple Developer Program membership, because CloudKit needs it.

## Getting started

Clone the repo, open `jossy.tools.xcodeproj`, choose your team and an iCloud container under *Signing & Capabilities*, and run.

## Roadmap

- [ ] **M0:** App skeleton, settings, sync, and API key storage
- [ ] **M1:** AI engine: on-device + Claude, router, Prompt Lab
- [ ] **M2:** Breakdown
- [ ] **M3:** Tone Rewriter and Tone Reader
- [ ] **M4:** Share extension, Shortcuts and Siri
- [ ] **M5:** Tinker art, animations, calm mode, accessibility pass
- [ ] **M6:** Brain Dump, Time Estimate, Explainer
- [ ] **M7:** Widgets, Live Activity focus timer, gentle nudges, Mac menu bar

## Docs

- [docs/SPEC.md](docs/SPEC.md): the full product and technical spec.
- [AGENTS.md](AGENTS.md): decisions, rules and current status, for coding agents (and future me).

## Credits

Inspired by the idea behind [goblin.tools](https://goblin.tools). This is an independent, original project with no affiliation.
