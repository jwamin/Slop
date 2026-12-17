# Working with agents

Long form of the "Roles", "Parallel work" and "Guardrails" sections in `AGENTS.md`.

## Lifecycle of a change
1. **Plan.** The orchestrator asks the architect for a plan: tasks, the exact files each may touch, shared-file conflicts, and the verification for each. The orchestrator writes it to `docs/PLAN.md` and the user approves it.
2. **Branch.** For each task: `git worktree add ../Shirty-worktrees/<name> -b task/<name>`.
3. **Implement.** One implementer per task, in parallel where files are disjoint. Each commits small, on its branch, with tests.
4. **Verify.** A tester runs the macOS tests (and an iOS compile check) in that worktree with its own `-derivedDataPath`, and reports exact results. It does not fix anything.
5. **Review.** A reviewer reads the diff against `AGENTS.md` and returns a verdict with findings. It does not edit.
6. **Fix loop.** Failures go back to the same implementer; steps 4 and 5 repeat.
7. **Merge.** Only the user merges (or tells the orchestrator to). Delete the worktree afterwards with `git worktree remove`.

## Conflicts
- Two tasks wanting the same file are sequenced, not parallelised.
- `project.pbxproj` rarely needs editing (synchronized groups), so a task that needs it is flagged to the orchestrator first.

## Enforcement
- `.claude/settings.json`: asks before `git push/merge/rebase/reset --hard/branch -D`; denies force pushes, `gh repo delete`, destructive `rm -rf`, and edits to `Shirty/Shirty.entitlements`.
- `.githooks/commit-msg` rejects Claude attribution. `.githooks/pre-commit` rejects `xcuserdata`, env files, keys and provisioning profiles.
- Role tool limits in the `agentic-kit` plugin's agent files: only the implementer has Edit/Write.
- The plugin's `PreToolUse` Bash hook (`guard-bash.sh`) denies or asks for the same risky git/rm/gh commands. It only ever restricts, fails open, and can be bypassed by unusual command forms such as `git -C <dir> push`, so `.claude/settings.json` and the git hooks remain as backup layers.

## Escalation
Stop and ask the user for: ambiguous requirements, guardrail conflicts, anything hard to reverse, or a need for a new dependency or a shared-file change.
