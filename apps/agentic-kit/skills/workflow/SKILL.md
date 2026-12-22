---
description: Run a role-based, parallel change with architect, implementer, tester and reviewer subagents in git worktrees. Use when planning or executing multi-file or parallelisable work in a project that uses agentic-kit.
---
Orchestrate the change below using the agentic-kit roles. You are the orchestrator; the project's `AGENTS.md` holds the build/test commands, Shared files, Protected paths and guardrails. Read it first and obey it.

## When to use this
Use it when the work splits into separable tasks on disjoint files, or touches a Shared file listed in the project's `AGENTS.md`. Each subagent re-reads the code it needs, so for a small or single-area change skip it and work directly, with plan mode only if the change is risky. The main session orchestrates and is the only one that writes the plan doc.

## 1. Plan
- Spawn the `agentic-kit:architect` subagent with the goal. It returns tasks, each with: goal, files it may touch, files it must not touch, tests to add, how to verify, and which tasks can run in parallel.
- Write the plan to the project's plan doc (the architect cannot). Show it to the user and **wait for approval**. Ask the user about every open question the architect raised.

## 2. Branch per task
For each task: `git worktree add ../<project>-worktrees/<name> -b task/<name>`, then `git -C ../<project>-worktrees/<name> submodule update --init` only if the project uses submodules.

## 3. Implement
- If a task changes how the app looks or feels, or the app has no design system or icon, run that task through `/agentic-kit:ui` instead (designer and ux-expert loops), then continue at step 4.
- Spawn one `agentic-kit:implementer` per task, in parallel only where the tasks' file lists are disjoint. Tasks sharing a Shared file run sequentially.
- Give each: its worktree path, branch, the task text, its file list, and the test command to run with its own build directory.

## 4. Verify
Spawn `agentic-kit:tester` per worktree. It reports exact results and does not fix anything. If anything fails, send the failure back to the same implementer and re-run.

## 5. Review
Spawn `agentic-kit:reviewer` per branch. It returns a verdict and ranked findings. Changes requested go back to the implementer; then repeat steps 4 and 5.

## 6. Hand over
Report per task: branch, commits, test results, what was and was not verified, review verdict. **Do not merge, push, or delete worktrees**; the user decides. Mention the commands for the user to merge (`git merge task/<name>`) and clean up (`git worktree remove ...`).

Escalate to the user instead of improvising when a requirement is ambiguous, a guardrail blocks the task, or a change would be hard to reverse.

If a section of the project's AGENTS.md is missing, tell the user and have each subagent apply its fallback: missing Protected paths or Shared files are treated as empty and reported (tasks touching the same file are still sequenced), and missing build/test commands mean stop and ask, never guess. If there is no AGENTS.md, suggest `/agentic-kit:init`.
