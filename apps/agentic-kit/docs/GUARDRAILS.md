# Guardrails

What is protected, where it is enforced, and how it can be bypassed. "Layer" is one of: **rule** (`AGENTS.md`, instructions Claude follows), **guard** (the plugin's `PreToolUse` hook), **perm** (`.claude/settings.json` permission rules), **git** (git hooks).

| Protection | Layer | Behaviour |
|---|---|---|
| Force push (`--force`, `--force-with-lease`, `-f`, `+ref`) | rule, guard, perm | denied |
| `gh repo delete` | rule, guard, perm | denied |
| `rm -rf /…` and `rm -rf ~…` | guard, perm | denied |
| `sudo`, writes to `git config --global/--system` (reads such as `--get`, `--list`, `get`, `list` are not blocked), `diskutil erase*`, `mkfs`, `dd … of=/dev/…` | guard (sudo/config/mkfs/dd/diskutil), perm (`sudo *`, `diskutil`, `mkfs`, `dd`; `git config --global/--system *` only asks) | denied by the guard |
| `rm -rf` of exactly `.`, `..`, `./*`, `*`, `~`, `$HOME` (`rm -rf .build`, `build`, `node_modules` stay allowed) | guard, perm (exact forms only) | denied |
| `curl`/`wget` piped into `sh`/`bash`/`zsh`, or `bash <(curl …)` | guard, perm (`sh`/`bash` pipes) | denied |
| `git commit --no-verify`, `-n`, `--amend`; `git clean`; `git stash drop/clear` | guard, perm | ask |
| `swift package resolve/update`, `xcodebuild archive/-exportArchive`, `brew/npm/pip/pip3 install`, `curl`, `wget`, `chmod` | guard, perm | ask |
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

## Allowlist tiers
`template/settings.json` ships three permission lists. Claude Code evaluates them **deny, then ask, then allow**: the first matching tier wins, so a matching `ask` still prompts when an `allow` also matches, and a broad `deny` beats a narrower `allow`. A `PreToolUse` hook deny (the guard) blocks before permission rules are consulted. In a compound command (`&&`, `;`, `|`, newlines) every part must be allowed; `deny` and `ask` match any part. `timeout`, `time`, `nice` and `nohup` are stripped before matching.

| Tier | Rules (all `Bash(...)`) |
|---|---|
| **allow** read-only | `git status\|diff\|log\|show\|blame\|ls-files\|rev-parse *`, `git worktree list *`, `gh pr view\|list\|diff\|checks\|status *`, `gh issue view\|list *`, `swift --version *`, `swift format lint *`, `xcodebuild -version *`, `xcodebuild -list *`, `jq *`, `shellcheck *`, `plutil -p *` |
| **allow** workflow | `swift build *`, `swift test *`, `xcodebuild build *`, `xcodebuild test *`, `git add *`, `git commit *`, `git worktree add *` |
| **ask** (beyond push/merge/rebase/reset --hard/branch -D/tag -d/worktree remove) | `git commit --no-verify*`, `git commit --amend*`, `git commit -n*`, `git commit * --no-verify*`, `git commit * -n *`, `git commit * --amend*`, `git -c core.hooksPath*`, `git config core.hooksPath*`, `git config --local core.hooksPath*`, `git diff\|log\|show*--output*`, `git format-patch*-o*`, `git config --global *`, `git config --system *`, `git clean *`, `git stash drop *`, `git stash clear*`, `swift package resolve*`, `swift package update*`, `xcodebuild -allowProvisioning*`, `xcodebuild * -allowProvisioning*`, `xcodebuild archive*`, `xcodebuild -exportArchive*`, `curl *`, `wget *`, `brew install *`, `npm install *`, `pip install *`, `pip3 install *`, `chmod *` |
| **deny** (beyond force push, `gh repo delete`, `rm -rf /*`, `rm -rf ~*`) | `rm -rf .`, `rm -rf ..`, `rm -rf ~`, `rm -rf $HOME`, `sudo *`, `diskutil erase*`, `mkfs*`, `dd * of=/dev/*`, `curl\|wget * \| sh`, `curl\|wget * \| sh *`, and the same with `bash` |

The permission glob cannot express `rm -rf ./*` or `rm -rf *` (a trailing `*` would also deny `rm -rf ./build`), so those two are denied by the guard only. `git config --global/--system` is an `ask` in settings because a settings deny can never be overridden by the user; the guard still denies writes and lets reads through. The pipe rules are written `| sh` and `| sh *` (not `| sh*`) so that `| shasum` and `| shellcheck` do not match. Rules containing `|` may not be matched per sub-command by Claude Code (unverified), so the guard is the effective layer for pipes.

- **Built-in read-only commands are not repeated.** Claude Code already auto-approves a read-only set in the working directory (`ls`, `cat`, `echo`, `pwd`, `head`, `tail`, `grep`, `find`, `wc`, `which`, `diff`, `stat`, `du`, `cd` and read-only git forms), so the allow list only adds what is missing.
- **Why build, test and commit are allowed by default.** They are the loop every task runs, and prompting for each would stall parallel implementers. What this means: `swift build/test` and `xcodebuild build/test` execute project code (build phases, test code, plugins) with your privileges, and `git add`/`git commit` write local history. Pushing, merging, rebasing, `--no-verify`, `-n` and `--amend` still ask or are denied, and the git hooks still run on every commit. Remove the rules from `.claude/settings.json` if you want prompts.
- **Prefix rules are fragile.** `Bash(git push*)`-style rules do not match `git -C . push`, `/usr/bin/curl`, `sh -c '…'` or other wrappers. That is why the guard matches the command text itself and why the permission lists are a second layer, not the only one. The guard's commit-flag check ignores quoted text, so `git commit -m "fix --no-verify"` does not prompt; the permission rule `git commit * --no-verify*` does match that text and will prompt, which errs on the safe side. Combined short flags (`-anm`), quoted forms (`"--no-verify"`) and abbreviated long flags (`--no-veri`, `--amen`) are caught only by the guard, which fails open when `python3` is missing; the flag-first and ` * ` settings forms cover the plain spellings only.
- **Things the allow list can still do.** `jq` can read files and the environment outside the repository (`jq -n env`) but cannot write. `git worktree add` can target any path. `agentic-init` re-adds any rule you removed from `allow` on its next run; to keep a command prompting, move it to `ask` in the project's `.claude/settings.json` instead of deleting it. `python3 -m json.tool` is not allowed because `json.tool IN OUT` writes a file and `python -m` runs code from the working directory.
- **Trust.** Project `allow` rules only apply once you have accepted workspace trust for the project; `deny` and `ask` rules always apply.

## Sources
- Claude Code permissions: https://code.claude.com/docs/en/permissions (rule syntax, evaluation order, `cmd *` vs `cmd*`, compound commands, built-in read-only commands, workspace trust).

## Known gaps
- **Pattern matching on text.** The guard matches the command string with regexes. It recognises git global options between `git` and the subcommand (`-C`, `-c`, `--git-dir`, `--work-tree`, `--namespace`, `--attr-source`, `--config-env`, `--super-prefix` (each with `=value` or a separate argument), any other `--long-option[=value]`, `-p`), including quoted, escaped and variable-based values. It can still be evaded by: a quoted command name (`"git" push -f`), backslash-newline continuations, aliases set inline (`git -c alias.p=push p -f`), command substitution, `eval`, wrapper scripts, and `sh -c` with built-up strings. Layers 3 and 4 are independent of it.
- **Command-position matching.** `rm`, `sudo`, `curl`, `wget`, `chmod`, installers, `dd`, `mkfs`, `diskutil` are recognised at the start of a command or after `; & | ( { ` + backtick, newline, env assignments, shell keywords (`if`, `elif`, `while`, `until`, `then`, `do`, `else`, `!`) and wrappers with their options (`env -i`, `time`, `nohup`, `nice -n 5`, `timeout -s KILL 10`, `xargs`, `exec`, `command`), and with a directory prefix (`/usr/bin/curl`). They are matched against the command with quoted strings and heredoc bodies removed (a single plain quoted word such as `"$HOME"` is kept, as are `$(...)` and backtick substitutions inside double quotes), so `git commit -m "deny sudo and mkfs"` is not blocked and `git rm -r --cached .` is not `rm`. `sh -c 'sudo …'`, `find -exec sudo`, `| env bash` and other indirections are not caught. The attribution check still reads the raw text.
- **Commit flags.** The guard tokenises the `git commit` command (after any git global options, quoted values included) and asks for `--no-verify` and `--amend` including unambiguous abbreviations (`--no-v…`, `--am…`), quoted forms, and any short-flag cluster containing `-n` before a value-taking letter (`-nm`, `-an`; `-mn` is the message `n`). Values of `-m/-F/-C/-c/-t` and `--message`-style options are skipped, so `git commit -m "fix -n"` is not flagged. If the text cannot be parsed (unterminated quote) the guard falls back to a loose text match and asks. `git clean -n` (dry run) also asks. Also asked: `GIT_CONFIG_*`, `GIT_EXTERNAL_DIFF`, `GIT_SSH_COMMAND`, `GIT_PAGER`, `GIT_EDITOR` assignments in front of a git command, and `xcodebuild … -allowProvisioning*`.
- **`rm` targets** are matched exactly (`.`, `..`, `./`, `./*`, `*`, `~`, `$HOME`, optionally quoted); `rm -rf $HOME/x`, `rm -rf ../*` variants beyond those and `find . -delete` are not covered (`~/…` and `/…` are, by the older rule).
- **Output flags and shell writes.** Allowed read-only commands can still write files through output flags the guard does not enumerate (it covers `git diff|log|show|blame --output`, `format-patch -o`; `sort`, `uniq` and `tree` are left off the allow list because of `-o` and file operands). The `Edit`/`Write` deny rules for Protected paths do not constrain what a shell command writes; the guard only covers the cases listed. The guard also asks on inline `-c`/`--config-env` for `core.hooksPath`, `fsmonitor`, `sshCommand`, `editor`, `pager`, `askPass`, `gitProxy` and on `git config` for them; other hook-bypassing config is not covered.
- **Permission rules are prefix matches.** The `Bash(git push*)` rules in `settings.json` do not match `git -C <dir> push`; the guard is the layer that catches those.
- **`ask` in non-interactive runs.** When nobody can answer, an `ask` is treated by Claude Code as not approved.
- **People.** Git hooks can be skipped with `--no-verify`; settings can be edited. These guard agents, not owners.
- **Managed policy.** Organisations can restrict which hooks run (for example `allowManagedHooksOnly`); plugin hooks may then not run. The project permission rules and git hooks still apply.
- **The hook's `if` filter** is best-effort per the docs, which is why the guard does its own matching.
- **Fresh clones** need `git config core.hooksPath .githooks` once.

## Changing the rules
- Edit the `DENY` and `ASK` lists in `scripts/guard_bash.py` (then add a case to `tests/test.sh`).
- Permission rules: `template/settings.json` is merged into projects by `agentic-init`; existing projects get new rules on their next `agentic-init` run (rules are only ever added).
- Hooks: edit `template/githooks/*`; projects pick the changes up with `agentic-init --update`.
