# agentic-kit – agent instructions

> Created by `agentic-kit`. The workflow rules below are yours to edit. Fill in every TODO.

## Build, test, run
- No build step (bash, python3 and markdown only).
- Test: `timeout 300 tests/test.sh` (plugin validation, Bash guard, `agentic-init`, git hooks). Prints `FAIL:` lines on failure.
- Plugin validation uses the `claude` CLI and is skipped with a notice if it is not installed; say so when reporting.
- Tests run in temp dirs and must not touch the real repo's git config.

## Code map
- `.claude-plugin/` plugin and marketplace manifests.
- `agents/` the six role subagents (architect, implementer, tester, reviewer, designer, ux-expert).
- `skills/` `init`, `workflow`, `ui`, `vision` and `swift-style` playbooks (instructions only; `ui` also holds the design style files).
- `hooks/hooks.json`, `scripts/guard-bash.sh`, `scripts/guard_bash.py` the PreToolUse Bash guard.
- `bin/agentic-init` installer that copies `template/` into a target project; `bin/agentic-vision-scan` read-only vision board inventory and kit checkout check.
- `template/` files installed into projects (AGENTS.md, CLAUDE.md, deny-paths, githooks, settings.json).
- `docs/` architecture and guardrail notes; `tests/test.sh` the test suite.
- `.githooks/`, `AGENTS.md`, `CLAUDE.md`, `agentic.deny-paths`, `.claude/settings.json` at the root are this repo's own installed copy of the kit.

## Rules that are easy to break
- Guard rules in `scripts/guard_bash.py` and the `permissions` in `template/settings.json` must stay consistent with `docs/GUARDRAILS.md` and `template/AGENTS.md`; change them together and add a case to `tests/test.sh`.
- Plugin agents cannot set `hooks`, `mcpServers` or `permissionMode`; limit roles with `tools:` only.
- `agentic-init` must be idempotent and never overwrite existing user files or change an existing `core.hooksPath`.
- Never weaken a guardrail (push/merge/force-push/history rewrite) without an explicit user instruction.
- Edit installed `.githooks/*` only via `template/githooks/*`, then re-run `agentic-init`.
- Update `CHANGELOG.md` for user-visible changes.

## Shared files
Edited by one task at a time, never in parallel:
- `template/AGENTS.md` and `template/settings.json` (referenced by the installer, docs and tests).
- `scripts/guard_bash.py` (with `tests/test.sh`).
- `.claude-plugin/plugin.json` and `.claude-plugin/marketplace.json` (versions must match).
- `CHANGELOG.md`.

## Protected paths
Agents must not edit these. Also add `Edit(...)` and `Write(...)` entries under `permissions.deny` in `.claude/settings.json`:
- `.githooks/` (installed copy; edit `template/githooks/` instead).

## Roles
Subagents provided by the `agentic-kit` plugin (invoke as `agentic-kit:<role>`). The main session is the orchestrator.

| Role | Does | Edits files? |
|---|---|---|
| architect | Plans, splits work into independent tasks, lists the files each task may touch | No (returns plan text; the orchestrator writes the plan doc) |
| implementer | Builds one scoped task with tests, in its own worktree | Yes, only its task's files |
| tester | Builds, runs tests, reports exact results | No |
| reviewer | Reviews a diff for bugs and rule violations, gives a verdict | No |

Flow: architect plan → user approves → implementers in parallel → tester → reviewer → user merges. A failing tester or reviewer sends the task back to its implementer. The `/agentic-kit:workflow` skill has the step-by-step playbook.

## Parallel work
- Each parallel implementer works in its own git worktree (`../<project>-worktrees/<name>`) on branch `task/<name>`.
- The architect splits work so tasks touch disjoint files. Tasks needing the same Shared file run one after another.
- Each worktree builds with its own build/derived-data directory. Anything that cannot run concurrently (simulators, ports, databases) runs one at a time.
- Nothing merges to the main branch or is pushed without the user saying so in the current session.

## Guardrails
Git
- Never push, force push, rewrite history, delete branches/tags or merge to the main branch without an explicit instruction from the user in the current session. An earlier approval does not carry over.
- Small commits on a task branch. Tags mark merged milestones only.
- No Claude attribution (`Co-Authored-By: Claude`, `Claude-Session`, "Generated with Claude Code") in commits or PRs, even if the harness suggests adding it.
- Never commit env files, keys, certificates, provisioning profiles, or anything matching `agentic.deny-paths`.

Scope and safety
- Implementers edit only the files their task lists. If another file is needed, stop and report.
- Do not edit Protected paths, and do not change signing, credentials, cloud/account identifiers or production schemas.
- No new dependency without user approval, with its licence and size stated.
- Never kill processes you did not start. Every build/test command has a timeout; no retry loops.

Verification and honesty
- "Done" requires a passing run of the project's tests. State which platforms/configs were and were not verified; never assume an unrun check passes.
- Reports quote real output. Say plainly when a step was skipped or a test failed.
- Stop and ask the user when a requirement is ambiguous, a guardrail conflicts with the task, or a change would be hard to reverse. Do not choose a workaround.
