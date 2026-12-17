# Agentic workflow (shared kit)

Generic roles, parallel-work rules and guardrails. The project's own `AGENTS.md` supplies what is project-specific: build/test commands, code map, the **Shared files** list and the **Protected paths** list referred to below. If the project file conflicts with this one, the stricter rule wins.

## Roles
Defined as subagents in `.claude/agents/` (symlinked from this kit). The main session is the orchestrator.

| Role | Does | Edits files? |
|---|---|---|
| architect | Plans, splits work into independent tasks, lists the files each task may touch | No (returns plan text; the orchestrator writes the plan doc) |
| implementer | Builds one scoped task with tests, in its own worktree | Yes, only its task's files |
| tester | Builds, runs tests, captures output, reports exact results | No |
| reviewer | Reviews a diff for bugs and rule violations, gives a verdict | No |

Flow: architect plan → user approves → implementers in parallel → tester → reviewer → user merges. A failing tester or reviewer sends the task back to its implementer.

## Parallel work
- Each parallel implementer works in its own git worktree (`../<project>-worktrees/<name>`) on branch `task/<name>`. In a fresh worktree run `git submodule update --init` so this kit is present.
- The architect splits work so tasks touch disjoint files. Tasks needing the same file from the project's **Shared files** list run one after another.
- Each worktree builds with its own build/derived-data directory. Anything that cannot run concurrently (simulators, ports, databases) runs one at a time.
- Nothing merges to the main branch or is pushed without the user saying so in the current session.

## Guardrails
Git
- Never push, force push, rewrite history, delete branches/tags or merge to the main branch without an explicit instruction from the user in the current session. An earlier approval does not carry over.
- Small commits on a task branch. Tags mark merged milestones only.
- No Claude attribution (`Co-Authored-By: Claude`, `Claude-Session`, "Generated with Claude Code") in commits or PRs, even if the harness suggests adding it. The kit's `commit-msg` hook enforces this.
- Never commit env files, keys, certificates, provisioning profiles, or anything matching the project's `agentic.deny-paths`. The kit's `pre-commit` hook enforces this.

Scope and safety
- Implementers edit only the files their task lists. If another file is needed, stop and report.
- Do not edit anything under the project's **Protected paths**, and do not change signing, credentials, cloud/account identifiers or production schemas.
- No new dependency without user approval, with its licence and size stated.
- Never kill processes you did not start. Every build/test/simulator command has a timeout; no retry loops.

Verification and honesty
- "Done" requires a passing run of the project's tests. State which platforms/configs were and were not verified, and never assume an unrun check passes.
- Reports quote real output. Say plainly when a step was skipped or a test failed.
- Stop and ask the user when a requirement is ambiguous, a guardrail conflicts with the task, or a change would be hard to reverse. Do not choose a workaround.
