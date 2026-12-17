# agentic-kit

A drop-in agent workflow for Claude Code projects, shared as a git submodule: four subagents (architect, implementer, tester, reviewer), parallel-work rules, guardrails, base permissions and git hooks.

Claude Code only reads `.claude/`, `CLAUDE.md` and `AGENTS.md` from the project itself and does not look inside submodules, so `install.sh` links the kit into the project.

## Use it in a project

```sh
git submodule add <kit-url> .agentic
.agentic/install.sh          # add --dry-run to preview
git add .gitmodules .agentic .claude AGENTS.md CLAUDE.md && git commit
```

`install.sh` is idempotent and:
1. Symlinks `agents/*.md` into `.claude/agents/` (an existing file with the same name is left alone, so a project can override a role).
2. Merges `settings.base.json` into `.claude/settings.json` (union of permission rules; never removes or reorders yours; needs `python3`).
3. Sets `core.hooksPath` to `.agentic/githooks` if unset (otherwise tells you to call the kit's hooks from your own).
4. Creates `AGENTS.md`/`CLAUDE.md` from templates if missing, or tells you the line to add. `CLAUDE.md` imports `@.agentic/AGENTS.base.md`.

Then fill in the project's `AGENTS.md`: build/test commands, code map, **Shared files**, **Protected paths** (and add matching `Edit(...)` denies to `.claude/settings.json`).

Add project-specific forbidden commit paths, one extended regex per line, to `agentic.deny-paths` at the repo root.

## Cloning / worktrees
`git clone --recurse-submodules`, or `git submodule update --init` in a fresh clone or new worktree. Until then the agent symlinks dangle.

## Updating
`git -C .agentic pull && .agentic/install.sh`, then commit the new submodule pointer. Pinning is by the commit the project records.

## What is in the kit
| Path | Purpose |
|---|---|
| `AGENTS.base.md` | Roles, parallel-work rules, guardrails (generic) |
| `agents/` | The four subagent definitions |
| `settings.base.json` | Ask/deny permission rules (force push, repo delete, destructive rm, ...) |
| `githooks/` | `commit-msg` (no Claude attribution), `pre-commit` (no secrets, plus `agentic.deny-paths`) |
| `templates/` | Starter `AGENTS.md` / `CLAUDE.md` |
| `install.sh` | Wires the kit into a project |
| `tests/install-test.sh` | Installs into a scratch project as a real submodule and checks it |

## Limits
- Symlinks: fine on macOS/Linux; on Windows enable `core.symlinks` or copy instead.
- The base rules cannot stop a human running git directly with `--no-verify`; they guard agents, not people.
- Model names in `agents/*.md` (`opus`, `inherit`) are defaults; override per project by replacing the symlink with your own file.
