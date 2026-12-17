# Guardrails

What is protected, where it is enforced, and how it can be bypassed. "Layer" is one of: **rule** (`AGENTS.md`, instructions Claude follows), **guard** (the plugin's `PreToolUse` hook), **perm** (`.claude/settings.json` permission rules), **git** (git hooks).

| Protection | Layer | Behaviour |
|---|---|---|
| Force push (`--force`, `--force-with-lease`, `-f`, `+ref`) | rule, guard, perm | denied |
| `gh repo delete` | rule, guard, perm | denied |
| `rm -rf /…` and `rm -rf ~…` | guard, perm | denied |
| Claude attribution in a commit message (`Co-Authored-By: Claude…`, `Claude-Session:`, "Generated with Claude Code") | rule, guard, git | denied in `git commit` commands and `gh pr create/edit` bodies; rejected by the `commit-msg` hook |
| `git push`, `merge`, `rebase` | rule, guard, perm | ask the user each time |
| `git reset --hard`, `branch -D`, `tag -d`, `worktree remove` | rule, guard, perm | ask |
| Secrets in commits (`.env*`, `*.p12`, `*.pem`, `*.key`, `*.mobileprovision`, `*.provisionprofile`, `credentials.json`) | rule, git | `pre-commit` rejects them |
| Project-specific forbidden paths | git | `agentic.deny-paths` patterns rejected by `pre-commit` |
| Editing Protected paths | rule, perm | only if you add `Edit(...)`/`Write(...)` deny rules |
| Subagent write access | agent `tools:` | only the implementer has `Edit`/`Write` |
| Scope, dependencies, timeouts, honesty about verification | rule | instructions only |

## How the guard decides
`scripts/guard_bash.py` receives the Bash tool call as JSON on stdin and prints a `PreToolUse` decision (`deny` or `ask`) or nothing. If several hooks disagree, Claude Code uses deny > defer > ask > allow (per the hooks docs).

The guard **fails open**: if `python3` is missing or the input is unreadable it prints nothing, so normal permissions apply. A hook that fails or times out does not block by default in Claude Code.

## Known gaps
- **Pattern matching on text.** The guard matches the command string. Command substitution, `eval`, aliases, wrapper scripts and `sh -c` with built-up strings can still evade a regex guard, as can commands assembled from variables or encoded. Layers 3 and 4 are independent of it.
- **Git global options.** Before this fix, global options between `git` and the subcommand (for example `git -C <dir> push`) bypassed the guard. The guard now accepts `-C`, `-c`, `--git-dir`, `--work-tree`, `--namespace`, `--config-env`, `--exec-path` and the flag-only options. The project permission rules in `settings.json` are prefix matches and still miss `git -C <dir> push`; the guard is the layer that catches those.
- **`ask` in non-interactive runs.** When nobody can answer, an `ask` is treated by Claude Code as not approved.
- **People.** Git hooks can be skipped with `--no-verify`; settings can be edited. These guard agents, not owners.
- **Managed policy.** Organisations can restrict which hooks run (for example `allowManagedHooksOnly`); plugin hooks may then not run. The project permission rules and git hooks still apply.
- **The hook's `if` filter** is best-effort per the docs, which is why the guard does its own matching.
- **Fresh clones** need `git config core.hooksPath .githooks` once.

## Changing the rules
- Edit the `DENY` and `ASK` lists in `scripts/guard_bash.py` (then add a case to `tests/test.sh`).
- Permission rules: `template/settings.json` is merged into projects by `agentic-init`; existing projects get new rules on their next `agentic-init` run (rules are only ever added).
- Hooks: edit `template/githooks/*`; projects pick the changes up with `agentic-init --update`.
