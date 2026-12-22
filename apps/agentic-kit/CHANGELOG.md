# Changelog

## 0.5.0
- Swift style skill: `skills/swift-style/SKILL.md` (`/agentic-kit:swift-style`), distilled from the Swift API Design Guidelines, Google Swift Style Guide, swift-format, Kodeco and Airbnb guides. Precedence: project AGENTS.md, then the project's `.swift-format`/SwiftLint config, then the skill.
- Roles: the implementer follows the skill on Swift projects and runs the project's lint command; the reviewer reports style violations as minor findings (unjustified force-unwrap, force-cast or `try!` outside tests may be major); the designer applies it to SwiftUI and UIKit code.
- `template/AGENTS.md` gains a Swift line under "Build, test, run" for the lint command.
- Allowlist in `template/settings.json`: read-only git/gh/swift/jq/shellcheck/plutil commands (`git status|diff|log|show|blame|ls-files|rev-parse`, `git worktree list`, `gh pr view|list|diff|checks|status`, `gh issue view|list`, `swift --version`, `swift format lint`, `xcodebuild -version|-list`, `jq`, `shellcheck`, `plutil -p`) and the workflow commands `swift build`, `swift test`, `xcodebuild build|test`, `git add`, `git commit`, `git worktree add`.
- New `ask` rules: `git commit` with `--no-verify`, `-n` or `--amend`; `git -c core.hooksPath...` and `git config core.hooksPath`; `--output` flags on git read commands; `git clean`; `git stash drop|clear`; `brew|npm|pip|pip3 install`; `curl`, `wget`, `chmod`; `swift package resolve|update`; `xcodebuild archive|-exportArchive`.
- New `deny` rules: `sudo`, writes to `git config --global|--system` (deny in the guard, `ask` in settings), dangerous `rm -rf` targets (`.`, `..`, `$HOME`; `./*` and `*` in the guard), `curl|wget` piped into a shell, `diskutil erase`, `mkfs`, `dd ... of=/dev/...`.
- Behaviour change for existing projects: `agentic-init --update` adds the allow rules for build, test and local git (additions only; nothing is removed). `git commit --no-verify/--amend` and hook-bypassing `git -c core.hooksPath` now ask, and the new denies apply. Projects that do not trust their own code should remove the workflow allow rules from `.claude/settings.json`.
- `python3 -m json.tool`, `sort`, `uniq` and `tree` are deliberately not allowed (output flags, file operands; `json.tool` can write files).
- `git config --global --get/--list` reads are allowed to proceed (only writes are denied; `ask` in settings).
- Upgrade note: `agentic-init --update` re-adds any template rule you removed; existing projects receive the allow list (build, test, local git) silently; review `.claude/settings.json` after updating.
- Known limits of the guard and the rules: see docs/GUARDRAILS.md.
- README: Swift style and Allowlist sections; guard decision count corrected.

## 0.4.1
- `/agentic-kit:workflow` gains a "When to use this" section (separable tasks or Shared files; small changes go direct). Projects' `CLAUDE.md` no longer says to spawn the subagents or use plan mode for every multi-file change; it points at the skill. `template/CLAUDE.md` is updated; installed copies are never overwritten, so edit them by hand.
- `template/AGENTS.md` Roles section is now a pointer to the plugin's agents and `/agentic-kit:workflow` instead of a copy of the role table, so projects can't drift from the six roles.

## 0.4.0
- The vision board is now global: one flat folder for all projects (`AGENTIC_VISION_BOARD` or `~/.config/agentic-kit/vision-board`). The design language lives in the kit as `skills/ui/design-language.md` and ships to every project through the plugin.
- `/agentic-kit:vision` writes the learnings on a new branch in a git worktree of a configured kit checkout (`AGENTIC_KIT_REPO` or `~/.config/agentic-kit/kit-repo`), commits there and never pushes. You review, push, open a PR and bump the version; projects update with `claude plugin update agentic-kit@agentic-kit`.
- `agentic-vision-scan` is flat: `--project` and `_global/` are removed. New `--check-kit` validates the kit checkout. Exit codes: 0 ok, 2 no board, 3 bad board path, 4 no kit repo, 5 invalid kit repo, 64 usage error. Reviewed state is machine-local at `~/.config/agentic-kit/vision-reviewed`.
- Roles (`designer`, `ux-expert`, `/agentic-kit:ui`) read the plugin's `skills/ui/design-language.md`. Precedence: project AGENTS.md Design section, then `design-language.md`, then `retrofuturism.md`.
- `template/AGENTS.md` Design line now says the design language comes from the plugin.
- A per-project `docs/design-language/VISION.md` from 0.3.0 is no longer read; delete it and its `Design language:` line.
- `skills/vision/VISION.template.md` is removed.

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
