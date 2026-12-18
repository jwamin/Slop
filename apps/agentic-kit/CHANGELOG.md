# Changelog

## 0.3.0
- Vision board: a folder outside the repo (iCloud Drive, Dropbox, saved Pinterest pins) where you drop images, fonts, palettes, icons, links and notes. Assets are never committed; only the distilled learnings are.
- `bin/agentic-vision-scan`: read-only inventory of the board (`--board`, `--project`, `--reviewed`, `--json`, `--emit-reviewed`); never writes files and reads no file contents except font names (via `fc-scan` when installed). Usage errors exit 64; exit 2 means no board configured, 3 a missing or unreadable board.
- `/agentic-kit:vision` skill and `skills/vision/VISION.template.md`: distil the board into a committed `docs/design-language/VISION.md` per project.
- Roles: `designer`, `ux-expert` and `/agentic-kit:ui` now read `VISION.md`.
- `template/AGENTS.md` Design section gains a `Design language:` line pointing at `VISION.md`.
- Precedence: project AGENTS.md Design section, then `VISION.md`, then `skills/ui/retrofuturism.md`.

## 0.2.0
- AGENTS.md contract: README table of the headings the agents rely on. `agentic-init` reports absent required headings (`missing`) and recommended ones (`note`), read-only, exit 0, also in `--dry-run`; `/agentic-kit:init` offers to append missing sections.
- Agent fallbacks: agents state what they do when an AGENTS.md section is missing; the template notes that headings must not be renamed.
- Guard handles git global options (`-C`, `-c`, `--git-dir`, `--no-pager`, any `--long-option`) before the subcommand; known gaps are listed in docs/GUARDRAILS.md.
- Changed guard behaviour: `git branch -d` no longer asks; forced-delete forms (`-D`, `-d -f`, `--delete --force`) ask; `git tag -D` is no longer matched (it is not a git flag).
- README: note to remove or rename existing project agents that shadow the plugin's.
- New roles `designer` and `ux-expert`, each with its own iterative loop, and the `/agentic-kit:ui` skill that runs them (max 3 rounds) before tester and reviewer.
- Retrofuturism house style and the rule "every app has one design system and an icon" (`skills/ui/retrofuturism.md`, new Design section in `template/AGENTS.md`).
- `/agentic-kit:workflow` hands UI tasks to `/agentic-kit:ui`; the architect marks tasks `ui` or `non-ui`.

## 0.1.0
- Plugin: four subagents (architect, implementer, tester, reviewer), `/agentic-kit:workflow` and `/agentic-kit:init` skills, `PreToolUse` Bash guard.
- `agentic-init` for project setup (AGENTS.md, CLAUDE.md, permission rules, git hooks).
- Restructured from the earlier git-submodule version; see docs/ARCHITECTURE.md for why.
