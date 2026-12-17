---
description: Set up the current project for the agentic-kit workflow (AGENTS.md, CLAUDE.md, permission rules, git hooks). Use when the user asks to set up, install or initialise agentic-kit in a project.
---
Set up this project for the agentic-kit workflow.

1. Run `agentic-init --dry-run` from the project root (it is on PATH while the plugin is enabled) and show the user what it would create or change. Then run `agentic-init`.
2. If `AGENTS.md` was just created from the template, fill in every `TODO` by inspecting the project: real build/test commands (with timeouts), a short code map, the "easy to break" rules, the Shared files list and the Protected paths list. Ask the user about anything you cannot determine from the code.
3. Add `Edit(<path>)` and `Write(<path>)` deny rules to `.claude/settings.json` for each Protected path.
4. If `agentic-init` reported `core.hooksPath` already set to something else, show the user the note and let them decide; do not change it.
5. Summarise what changed. Do not commit or push; leave that to the user.
