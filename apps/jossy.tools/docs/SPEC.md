# jossy.tools — Product & Technical Spec

*Version 0.2 · 2026-11-21 · personal project*

A pocket toolkit of small, playful AI helpers for executive function and communication: breaking tasks down, reading and rewriting tone, untangling brain dumps.

---

## 1. Goals and non-goals

**Goals**
- Each tool takes under 10 seconds from opening the app to a useful result.
- One tool per screen, one main input, at most two settings.
- Works offline wherever possible (on-device AI first).
- Feels friendly and fun, with an off switch for the fun on bad days.
- iPhone, iPad and Mac from a single SwiftUI codebase.

**Non-goals (for now)**
- Accounts, a backend server, a paid tier or App Store distribution.
- Android or web.
- Collaboration or shared lists.

---

## 2. Platforms and stack

| Area | Choice |
|---|---|
| OS minimum | iOS 26, iPadOS 26, macOS 26 |
| UI | SwiftUI (`NavigationSplitView` on iPad and Mac, stacks on iPhone) |
| Persistence | Core Data with `NSPersistentCloudKitContainer`, synced through CloudKit (private database) |
| On-device AI | Apple Foundation Models framework (`LanguageModelSession`, `@Generable`) |
| Cloud AI | Claude API over HTTPS using `URLSession` (no official Swift SDK) |
| Secrets | Claude API key in Keychain, synced with iCloud Keychain |
| System integration | App Intents, Share extension, WidgetKit, ActivityKit, UserNotifications |
| Dependencies | None at first; add packages only when they clearly earn their place |

---

## 3. Mascot and voice

**Tinker**, a small, slightly scruffy raccoon who wears a tool belt far too big for them. Tinker loves rummaging through the mess of your brain and finding the useful bits.

- **Look:** round, soft shapes; a striped tail; goggles pushed up on the forehead; a belt of mismatched tiny tools.
- **Poses:** idle, rummaging (loading), thumbs-up (done), confused (error), sleeping (offline/calm).
- **Voice:** warm, cheeky, never sarcastic toward the user. Short sentences.
- **Loading lines** (rotate at random):
  - "Rummaging through the bins…"
  - "Untangling the string…"
  - "Sharpening a very small pencil…"
  - "Consulting the snack-based oracle…"
- **Celebrations:** finishing a task triggers confetti, a short haptic and an optional chirp.
- **Calm mode** (setting): no jokes, no confetti, plain loading text and muted colours. Also switches on automatically when the system **Reduce Motion** setting is on, for animations only.

**Palette:** warm charcoal, cream, and a teal accent, with each tool getting its own secondary colour. Supports light and dark modes and the high-contrast variants.

---

## 4. Navigation

- **Home:** a grid of tool cards. Each card has an icon, name and one-line description, plus a "Continue" strip showing the most recent unfinished task list.
- **iPad and Mac:** sidebar listing the tools, the task lists and History; content on the right.
- **History:** every run of every tool, searchable, with swipe to delete.
- **Settings:** see section 9.

---

## 5. Tools

Every tool shares:
- A text input with dictation and paste buttons.
- A **"Think harder"** toggle that forces the Claude engine.
- Results with **Copy**, **Share**, **Regenerate**, and **Shorter / Longer** where relevant.
- Each run is saved to History.

### 5.1 Breakdown *(MVP)*
Turns a task into steps.

- **Input:** a task, e.g. "clean the kitchen".
- **Setting:** *Spice level* 1–5, from "just the gist" to "every tiny step". Shown as chilli icons.
- **Output:** an ordered list of steps (3–12 depending on spice level).
- **Interactions:**
  - Tick off a step.
  - Drag to reorder.
  - Swipe to edit or delete.
  - Add a step by hand.
  - **Break down further:** tap the wand on any step to generate its sub-steps inline, nested as deep as you want.
  - **Estimate** (Phase 2): adds a time range per step.
- **Saving:** each breakdown becomes a `TaskList` that syncs.
- **Engine:** on-device by default; Claude for spice 4–5 or "Think harder".

### 5.2 Tone Rewriter *(MVP)*
Rewrites text in a chosen tone.

- **Input:** text to rewrite.
- **Setting:** target tone. Choose one or more of:
  - more formal / more casual
  - kinder / more direct
  - simpler / more professional
  - shorter
- **Output:** the rewritten text, with a "Show changes" view that highlights the differences.
- **Engine:** on-device by default; Claude for inputs over about 1,500 characters or "Think harder".

### 5.3 Tone Reader *(MVP)*
Explains how a message probably comes across.

- **Input:** a message you received (or one you're about to send).
- **Output:**
  - An overall reading, e.g. "Friendly but in a hurry".
  - A few tone tags with confidence levels: *friendly*, *frustrated*, *sarcastic*, *passive-aggressive*, *neutral*, *urgent*, *anxious* and so on.
  - Short evidence quoted from the message for each tag.
  - "What they might want from you", in one or two lines.
  - A disclaimer that this is a guess, not mind-reading.
- **Engine:** **Claude by default**, because tone is nuanced. On-device when offline, with a note saying so.

### 5.4 Brain Dump → Tasks *(Phase 2)*
Turns rambling into a task list.

- **Input:** long free text or a dictated stream of thought.
- **Output:** a list of tasks, each with an optional category and a "feels urgent" flag. Select any of them to send to Breakdown or save as a list.
- **Engine:** Claude by default (long input); on-device for short dumps.

### 5.5 Time Estimate *(Phase 2)*
Gives a realistic time range for a task.

- **Input:** a task, or a whole `TaskList`.
- **Setting:** *My pace*: "I'm usually quick" / "average" / "things take me longer".
- **Output:** a range per item plus a total, e.g. "25–40 min". Saved onto task items when used on a list.
- **Engine:** on-device.

### 5.6 Explainer *(Phase 2)*
Explains a topic at a chosen level.

- **Input:** a topic or question.
- **Setting:** level: "like I'm 5" / "plain" / "expert".
- **Output:** an explanation with an optional analogy and "go deeper" follow-up buttons.
- **Engine:** Claude by default; on-device for the "like I'm 5" and "plain" levels when offline.

---

## 6. AI engine layer

### 6.1 Interface

```swift
protocol AIEngine {
    var kind: EngineKind { get }            // .onDevice, .claude
    var isAvailable: Bool { get async }
    func run<T: ToolOutput>(_ request: ToolRequest<T>) async throws -> T
}
```

- Each tool defines a `ToolRequest` holding its instructions, input, settings and a **structured output type**.
- Output types are Swift structs. They are `@Generable` for Foundation Models, and the same structs are exported as a JSON schema for Claude's structured outputs (`output_config.format`).
- No free-text parsing anywhere.

### 6.2 Routing

An `EngineRouter` decides which engine runs each request:

1. "Think harder" is on → **Claude**.
2. The tool's default is Claude and the device is online with an API key set → **Claude**.
3. The request is above the tool's on-device limit (input length, spice level) and the device is online → **Claude**.
4. On-device model available → **on-device**.
5. Otherwise → **Claude** if possible, or a friendly error from Tinker.

If one engine fails, try the other once and show a small badge saying which engine answered.

### 6.3 On-device (Foundation Models)

- Check `SystemLanguageModel.default.availability`. Apple Intelligence may be off, still downloading, or unsupported on the device.
- Start a fresh `LanguageModelSession` per run, with the tool's instructions.
- Use guided generation with the `@Generable` output types.
- Keep prompts short; the on-device model has a small context window.

### 6.4 Claude

- **Endpoint:** `POST https://api.anthropic.com/v1/messages`, with headers `x-api-key` and `anthropic-version` (kept in one constant).
- **Model:** set in Settings. Default `claude-opus-5-5`. `claude-haiku-5-5` is a much cheaper option for everyday tools.
- **Effort:** `output_config.effort` `low` for Rewriter and Estimate, `medium` for the rest.
- **Structured output:** `output_config.format` with the tool's JSON schema.
- **Streaming:** for Explainer and the Rewriter text, so results appear as they're written.
- **Refusals:** check `stop_reason` before reading content. If it's `refusal`, show a gentle message. Enable the API's server-side fallbacks as well.
- **Errors:** retry 429 and 5xx responses with backoff, at most twice. A 401 shows "Your API key needs a look" with a link to Settings.
- **Prompt caching:** not needed at first; the prompts are short.

### 6.5 Prompts

- Prompts are versioned text resources (`Prompts/<tool>.md`), not inline strings.
- Shared preamble: *"You help a neurodivergent adult with executive function and communication. Be concrete, kind and brief. Never moralise. Output only the requested structure."*
- Tool-specific instructions go after it, e.g. for Breakdown: *"Split the task into {n} concrete, physical, verb-first steps. Each step must be doable in one go. No vague steps like 'get organised'."*
- A hidden **Prompt Lab** screen (debug builds only) runs the same input on both engines side by side, for tuning.

---

## 7. Data model (Core Data)

Defined in `Core/Data/jossy_tools.xcdatamodeld` with hand-written `NSManagedObject` subclasses in `Core/Data/Entities.swift`. CloudKit rules apply: every attribute is optional or has a default, there are no unique constraints, relationships are optional with inverses, and none are ordered. `id` and the dates are set in `awakeFromInsert`. The sketch below shows the shape; the model file is the source of truth.

```
TaskList      id UUID?, title String = "", createdAt Date?, updatedAt Date?,
              spiceLevel Int16 = 3, isArchived Bool = false
              items ->> TaskItem (cascade, inverse: list)

TaskItem      id UUID?, text String = "", order Double = 0 (fractional ordering),
              isDone Bool = false, doneAt Date?, estimateMinLow Int32?, estimateMinHigh Int32?
              list -> TaskList (nullify), parent -> TaskItem (nullify),
              children ->> TaskItem (cascade, inverse: parent)

HistoryEntry  id UUID?, tool String = "" (ToolKind raw value), input String = "",
              outputJSON Binary? (encoded structured output), engine String = "" ("onDevice" | "claude"),
              createdAt Date?, isPinned Bool = false
```

- Settings live in `UserDefaults`, synced with `NSUbiquitousKeyValueStore`.
- The API key lives only in the Keychain.
- History is trimmed automatically after N days (setting, default 90); pinned entries are kept.

---

## 8. System integrations

| Integration | Behaviour | Phase |
|---|---|---|
| **Share extension** | Shared text offers "Rewrite tone" and "Read tone"; results appear in a compact sheet with Copy and Replace | MVP |
| **App Intents** | `BreakDownTaskIntent`, `RewriteToneIntent`, `ReadToneIntent`, `NextStepIntent` → Shortcuts, Siri, Spotlight, Action button | MVP |
| **Widgets** | "Next step" (small): current list and its next undone step, with an interactive tick button. "Today" (medium): pinned lists | 2 |
| **Live Activity** | Focus timer on the current step, shown on the lock screen and Dynamic Island, with a "done" button | 2 |
| **Notifications** | Optional gentle nudges for lists untouched for X hours, worded by Tinker | 2 |
| **Mac** | Menu bar extra for quick tone rewrite of the clipboard; keyboard shortcuts | 2 |
| **Watch** | Tick off the next step | Later |

---

## 9. Settings

- **AI**
  - Claude API key: paste, test and remove it.
  - Claude model.
  - Prefer on-device / Prefer Claude / Automatic (default).
  - Allow Claude on cellular.
- **Personality:** calm mode, sounds, haptics, confetti.
- **Breakdown:** default spice level.
- **Estimate:** my pace.
- **History:** retention period, clear all.
- **Accessibility:** dyslexia-friendly font option and a step-text size override. Dynamic Type is honoured everywhere regardless.
- **About:** version, engine status (on-device model availability).

---

## 10. Privacy and security

- No analytics and no server of our own.
- On-device runs never leave the device.
- Claude runs send only the tool's input to Anthropic's API.
- Each result shows which engine produced it.
- The API key never appears in logs, crash reports or Core Data.
- Consider an "always on-device" lock for the Tone Reader, for sensitive messages.

---

## 11. Project structure

```
jossy.tools/
├── jossy.tools.xcodeproj    # app sources live in jossy.tools/ (folder-synchronised)
├── App/                    # App entry, root navigation, settings
├── Features/
│   ├── Breakdown/
│   ├── ToneRewriter/
│   ├── ToneReader/
│   ├── BrainDump/          # phase 2
│   ├── Estimate/           # phase 2
│   └── Explainer/          # phase 2
├── Core/
│   ├── AI/                 # AIEngine, EngineRouter, OnDeviceEngine, ClaudeEngine, schemas
│   ├── Prompts/            # <tool>.md prompt resources
│   ├── Data/               # Core Data model, entity classes, PersistenceController
│   └── Design/             # colours, typography, Tinker assets, loading lines
├── Extensions/
│   ├── ShareExtension/
│   ├── Widgets/            # phase 2 (widgets + Live Activity)
│   └── Intents/            # App Intents (in app target or extension)
├── Tests/
│   ├── CoreTests/          # router, schema, parsing
│   └── PromptEvals/        # fixed inputs → expected properties
└── docs/
    └── SPEC.md
```

---

## 12. Milestones

| # | Milestone | Done when |
|---|---|---|
| M0 | Skeleton | App runs on iPhone and Mac with home grid, settings, Core Data + CloudKit and Keychain key storage |
| M1 | AI engine | Router plus both engines working, with a Prompt Lab comparing them on the same input |
| M2 | Breakdown | Generate, nested breakdown, tick, reorder, edit and save lists; synced across devices |
| M3 | Tone tools | Rewriter and Reader complete, with History |
| M4 | System hooks | Share extension and App Intents for the three tools |
| M5 | Polish | Tinker art and animations, calm mode, accessibility pass |
| — | **MVP complete** | Daily-driver test for a week |
| M6 | Phase 2 tools | Brain Dump, Estimate, Explainer |
| M7 | Glanceables | Widgets, Live Activity focus timer, nudges, Mac menu bar extra |

---

## 13. Open questions

- Tinker's art: draw it yourself, commission it, or start with SF Symbols plus a placeholder?
- Should "Break down further" on a step use the parent list's spice level, or one level higher?
- Does Tone Reader also need a "how will *my* message land?" mode before sending, or is the Rewriter enough?
- When distributing to your own devices: personal team via Xcode (re-sign every 7 days), or the paid developer programme (TestFlight, CloudKit in production)? CloudKit realistically needs the paid programme.
