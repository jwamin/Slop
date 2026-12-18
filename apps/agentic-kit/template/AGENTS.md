# <Project> – agent instructions

> Created by `agentic-kit`. The workflow rules below are yours to edit. Fill in every TODO.
> The agents read the sections "Build, test, run", "Design", "Rules that are easy to break", "Shared files" and "Protected paths" by name, so do not rename them.

## Build, test, run
- TODO: the exact commands agents must use to build and test, each with a timeout.
- TODO: anything flaky or environment-specific agents must know (simulators, ports, credentials, required env vars).
- Swift projects: follow `skills/swift-style/SKILL.md` from the agentic-kit plugin; formatter/lint command: TODO (suggest `timeout 120 swift format lint --strict -r Sources Tests`). The project's own `.swift-format` overrides the skill.

## Code map
- TODO: directories/modules and what lives where.

## Rules that are easy to break
- TODO: project invariants a reviewer should check on every diff.

## Shared files
Edited by one task at a time, never in parallel:
- TODO: e.g. lockfiles, generated project files, schema/model files, central types.

## Protected paths
Agents must not edit these. Also add `Edit(...)` and `Write(...)` entries under `permissions.deny` in `.claude/settings.json`:
- TODO: e.g. signing/entitlements, credentials, production config.

## Design
House style is retrofuturism: bright flat colour blocks, very large type, consistent proportions, fun. Rule: every app has one design system (tokens plus `DESIGN.md`) and a suitable icon; UI code uses tokens, never one-off values. Details and checklist: `skills/ui/retrofuturism.md` in the agentic-kit plugin.
- Design tokens file: TODO
- Icon source: TODO
- Design language: comes from the agentic-kit plugin (`skills/ui/design-language.md`, maintained with /agentic-kit:vision). Record only project deviations in this section.

## Roles
Subagents provided by the `agentic-kit` plugin (invoke as `agentic-kit:<role>`). The main session is the orchestrator.

| Role | Does | Edits files? |
|---|---|---|
| architect | Plans, splits work into independent tasks, lists the files each task may touch | No (returns plan text; the orchestrator writes the plan doc) |
| implementer | Builds one scoped task with tests, in its own worktree | Yes, only its task's files |
| tester | Builds, runs tests, reports exact results | No |
| reviewer | Reviews a diff for bugs and rule violations, gives a verdict | No |
| designer | Owns the design system and icon, applies UI changes in the house style, iterates on its own checklist | Yes, only its task's files |
| ux-expert | Audits UI for flow, accessibility, hierarchy, copy and consistency; re-audits after fixes | No |

Flow: architect plan → user approves → implementers in parallel → tester → reviewer → user merges. A failing tester or reviewer sends the task back to its implementer. UI tasks add a loop: designer ↔ ux-expert (max 3 rounds), then tester and reviewer. The `/agentic-kit:workflow` skill has the step-by-step playbook and `/agentic-kit:ui` the UI loop.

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
- Do not skip git hooks (`--no-verify`, `-c core.hooksPath`), amend commits, change global git config or use sudo without the user's say-so in the current session.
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
