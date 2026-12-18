# Architecture

## Two parts, because of what a plugin can and cannot carry

Claude Code plugins (per the plugin docs) can ship agents, skills, hooks, MCP servers and more from standard folders at the plugin root. They cannot ship everything a project needs for a safe agent workflow:

| Need | Plugin can carry it? | Where it lives |
|---|---|---|
| Subagent definitions | Yes | `agents/` in the plugin |
| Step-by-step playbook | Yes, as a skill | `skills/workflow/` |
| Block/ask on dangerous Bash commands | Yes, as a `PreToolUse` hook | `hooks/hooks.json`, `scripts/guard*` |
| Vision board scan and distil | Yes, as a script on PATH and a skill | `bin/agentic-vision-scan`, `skills/vision/` |
| The distilled design-language learnings | Yes, a kit file shipped to every project | `skills/ui/design-language.md` |
| Swift style rules (naming, formatting, practices) | Yes, as a skill | `skills/swift-style/SKILL.md` |
| The vision board's assets (images, fonts, palettes) | **No, by design.** One global folder outside every repo; only distilled learnings enter the kit | a folder in iCloud Drive/Dropbox, path in `AGENTIC_VISION_BOARD` or `~/.config/agentic-kit/vision-board` |
| Always-on project instructions | **No.** A `CLAUDE.md` at the plugin root is not loaded as context | the project's `AGENTS.md`/`CLAUDE.md`, from `template/` |
| Permission rules (`allow`/`ask`/`deny`) | **No.** A plugin's `settings.json` currently supports only `agent` and `subagentStatusLine` | the project's `.claude/settings.json`, merged by `agentic-init` |
| Allowlist of safe commands (read-only git/gh/swift, build, test, local git) | **No.** Same limit as permission rules, so it ships in the template | `template/settings.json` `permissions.allow`, merged into the project's `.claude/settings.json` by `agentic-init` |
| Git hooks (commit-msg, pre-commit) | **No.** They are git's, not Claude Code's, and must be in the repo so teammates get them | the project's `.githooks/`, copied by `agentic-init` |

Vision board assets stay out of every repo because they are large, licensed by third parties, and change without a commit. Only distilled learnings enter the kit, in `skills/ui/design-language.md`, with no asset file names.

So: the **plugin** is the shared, versioned, updatable part, and the **template** (installed by `agentic-init`) is the small set of files that must belong to each project and can be edited there.

## Why not a git submodule?
An earlier version of this kit was a submodule with an installer. Claude Code does not read agents, settings or instructions from inside a submodule, so the installer had to symlink files in and merge settings, and fresh clones and worktrees had dangling links until `git submodule update --init`. A plugin is the native distribution mechanism: no links, one-command install and update.

## Defence in depth
Each dangerous action is guarded in more than one place, because each layer has gaps (see [GUARDRAILS.md](GUARDRAILS.md)):

1. The project's written rules in `AGENTS.md` (instructions Claude follows).
2. The plugin's `PreToolUse` guard (blocks or asks before the command runs).
3. The project's `permissions` rules (the harness enforces them).
4. Git hooks (enforced by git itself, whoever commits).

## Data flow of a run
`/agentic-kit:workflow` is only instructions; the orchestrator is the main Claude session. It spawns the namespaced subagents (`agentic-kit:architect`, ...). Subagents get the tools listed in their frontmatter (only the implementer has `Edit`/`Write`), they read the project's `AGENTS.md`, and they return text to the orchestrator. Parallelism comes from separate worktrees, not from the agents sharing a checkout.

## Plugin agent constraints
Per the plugin docs, plugin agents cannot set `hooks`, `mcpServers` or `permissionMode` in their frontmatter (those are ignored). That is why the role limits are expressed with `tools:` and why enforcement sits in plugin-level hooks and project settings.
