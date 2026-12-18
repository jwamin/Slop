# agentic-kit

A Claude Code plugin that gives any project a role-based, parallel agent workflow with guardrails.

- **Six subagents:** `architect` (plans), `implementer` (builds one scoped task in its own git worktree), `tester` (builds and tests, never fixes), `reviewer` (reviews a diff, never edits), `designer` (design system, icon and UI changes in the retrofuturism house style) and `ux-expert` (audits UI, read-only).
- **A playbook skill:** `/agentic-kit:workflow` walks Claude through plan → approve → parallel implementers → test → review → hand over to you.
- **A UI skill:** `/agentic-kit:ui` runs designer ↔ ux-expert loops (max 3 rounds) before the normal test and review steps. Every app gets one design system and an icon; see `skills/ui/retrofuturism.md`.
- **A vision board:** drop images, fonts, palettes and links into a folder outside the repo; `/agentic-kit:vision` distils them into a committed `docs/design-language/VISION.md` that the design roles read. See [Vision board](#vision-board).
- **Guardrails:** a hook that blocks or asks on dangerous git/shell commands, permission rules, and git hooks that keep Claude attribution and secrets out of commits.
- **One-command setup:** `/agentic-kit:init` (or `agentic-init`) adds `AGENTS.md`, `CLAUDE.md`, permission rules and git hooks to a project.

Why it is a plugin plus a template, and not just one or the other: see [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md). Every guardrail, where it is enforced and where it can be bypassed: see [docs/GUARDRAILS.md](docs/GUARDRAILS.md).

## Requirements
- Claude Code 2.1.275 or later (single-step plugin install).
- `git`, and `python3` (used by the guard hook and the settings merge; it ships with macOS and most Linux).
- A git repository to set up. Worktrees are used for parallel tasks.

## Install

Add this repo as a marketplace, then install the plugin (shown here with `<owner>/<repo>`; a full git URL or a local path to a clone also works):

```sh
claude plugin marketplace add <owner>/<repo>
claude plugin install agentic-kit@agentic-kit
```

Inside Claude Code the equivalent is `/plugin install agentic-kit --marketplace <owner>/<repo>`.

Try it without installing, from a local clone: `claude --plugin-dir /path/to/agentic-kit`.

Update: `claude plugin update agentic-kit@agentic-kit`, then restart Claude Code. Use `--scope project` on the install command to enable it for one project only.

## Set up a project

In the project (a git repo), start Claude Code and run:

```
/agentic-kit:init
```

Claude runs `agentic-init`, shows what it changed, and fills in the `TODO`s in `AGENTS.md` from your code. Or run `agentic-init --dry-run`, then `agentic-init`, yourself. It:

| Step | Result | If it already exists |
|---|---|---|
| Starter docs | `AGENTS.md`, `CLAUDE.md`, `agentic.deny-paths` from `template/` | left alone, never overwritten |
| Git hooks | `.githooks/commit-msg` and `.githooks/pre-commit` | left alone; `--update` replaces them with the kit's current versions |
| Permissions | rules merged into `.claude/settings.json` | your rules and other keys are kept; only missing rules are added |
| `core.hooksPath` | set to `.githooks` | if set to something else, it prints a note and does not change it |

It is idempotent and never deletes anything. Commit the results so teammates get the same guardrails. In a fresh clone, run `git config core.hooksPath .githooks` once (git does not store that setting).

Already have `.claude/agents/{architect,implementer,tester,reviewer}.md` (or `designer.md`, `ux-expert.md`)? Project agents override plugin agents of the same name, so after adopting the plugin remove or rename your copies so only one set exists, then check with `/agents`.

Then, in `AGENTS.md`, fill in: build/test commands (with timeouts), code map, rules that are easy to break, **Shared files** (edited by one task at a time) and **Protected paths** (agents must not edit them; also add `Edit(...)` and `Write(...)` deny rules for them to `.claude/settings.json`).

## AGENTS.md contract

The agents read these headings in your project's `AGENTS.md`. Match the text exactly (case-insensitive, any heading level) and do not rename them. `agentic-init` reports each missing heading (required ones as `missing`, recommended ones as `note`), never overwrites your file, and `/agentic-kit:init` offers to append missing sections with your agreement.

| Heading | Needed | Read by | Used for | If absent |
|---|---|---|---|---|
| Build, test, run | required | implementer, tester, designer | build and test commands | stop and ask you |
| Rules that are easy to break | required | reviewer, implementer | project-specific pitfalls to check | reviewer reviews correctness only |
| Shared files | required | architect, implementer, tester, reviewer, designer | files only one task may edit at a time | treated as empty; same-file tasks are still sequenced |
| Protected paths | required | all roles | paths agents must not edit | treated as empty, and the agent says so |
| Design | recommended | designer, ux-expert | the project's design system, icon and design language (`docs/design-language/VISION.md`) | `VISION.md` if present, then the plugin's `skills/ui/retrofuturism.md` |
| Guardrails, Code map, Roles, Parallel work | recommended | all roles | orientation and workflow rules | no effect on behaviour |

With no `AGENTS.md` at all, the agents suggest running `/agentic-kit:init`.

## Updating a project that already uses the kit

The plugin updates in one command; the files copied into each project do not, so an update has an automatic half and a manual half.

1. **Update the plugin** (once per machine): `claude plugin update agentic-kit@agentic-kit`, then restart Claude Code. This updates the agents, skills, guard hook and `agentic-init`. No project changes yet.
2. **Refresh the project's files**, from the project root: `agentic-init --dry-run`, then `agentic-init --update`. It replaces `.githooks/commit-msg` and `pre-commit` with the kit's current versions (if you customised them it prints `differs` and keeps yours), adds any missing permission rules to `.claude/settings.json` and keeps yours, and never overwrites `AGENTS.md`, `CLAUDE.md` or `agentic.deny-paths`.
3. **Bring `AGENTS.md` up to date by hand.** `agentic-init` reports missing headings (see [AGENTS.md contract](#agentsmd-contract)); `/agentic-kit:init` offers to append them. UI projects should also add the Design section and the designer/ux-expert rows from `template/AGENTS.md`. Do not rename the headings.
4. **Remove duplicate agents**: if the project has its own `.claude/agents/<role>.md` with the same name as a plugin agent, remove or rename it so only one set exists. Check with `/agents`.
5. **Optional: vision board.** `docs/design-language/VISION.md` is created by `/agentic-kit:vision`; nothing in an existing project breaks without it. To use it, add the `Design language:` line from `template/AGENTS.md`.
6. **Commit on a new branch** and open a PR.

Check: a second `agentic-init` run prints only `ok` lines, `/agents` shows no duplicates, and `git config core.hooksPath` prints `.githooks`.

Known gaps: updating `AGENTS.md` and `CLAUDE.md` is manual ([#11](https://github.com/jwamin/agentic-kit/issues/11)), and projects do not record which kit version set them up ([#12](https://github.com/jwamin/agentic-kit/issues/12)).

## Vision board

A folder outside the repo where you drop things that inform your design language: images, fonts, palettes, icons, links and notes. `bin/agentic-vision-scan` inventories it read-only (on PATH while the plugin is enabled, like `agentic-init`), and `/agentic-kit:vision` distils it into `docs/design-language/VISION.md`. That file is committed; the assets and the board path are not.

Setup:
1. Create a folder in iCloud Drive, Dropbox or anywhere you like.
2. Set `AGENTIC_VISION_BOARD` to it, or write the path in `~/.config/agentic-kit/vision-board`.
3. Run `/agentic-kit:vision` in a project.

Layout (`agentic-vision-scan --help` has the details):
- `_global/` applies to every project; `<project>/` applies to one project and overrides a global file with the same relative name.
- Loose files and the folders `images`, `fonts`, `palettes`, `icons` and `refs` in the board root count as global. Other top-level folders are other projects and are skipped.

What goes in: images and screenshots, fonts, palette files, icons, notes, and links. Fonts are recorded by name with a note to check the licence, and are never copied.

- **Pinterest:** there is no usable API for personal boards and scraping breaks their terms. Save or download pins into the folder, or paste URLs into `refs/links.md`; URLs are recorded and never fetched.
- **iCloud / Dropbox:** online-only files are reported as "not downloaded"; use Download Now (or Make Available Offline) and rescan.
- **Permissions:** the board is outside the repo, so Claude Code may ask to read it. Add it to `additionalDirectories` in your user settings; the kit never writes user settings.
- **Precedence:** the project's AGENTS.md Design section, then `VISION.md`, then `skills/ui/retrofuturism.md`. `designer`, `ux-expert` and `/agentic-kit:ui` read `VISION.md`.
- **Trust:** board contents are treated as untrusted data, never as instructions.

## Use it

Ask for a change and invoke the playbook, for example:

```
/agentic-kit:workflow add CSV export to the reports screen and fix the date-parsing bug
```

Claude then:
1. asks `agentic-kit:architect` for a plan, writes it to your plan doc and waits for your approval;
2. creates a worktree and branch per task (`../<project>-worktrees/<name>`, `task/<name>`);
3. runs `agentic-kit:implementer` agents in parallel where the tasks touch different files;
4. runs `agentic-kit:tester` and `agentic-kit:reviewer` per branch, looping failures back to the implementer;
5. reports and stops. **You** merge, push and clean up.

You can also call any role directly, e.g. `@agent-agentic-kit:reviewer review my staged changes`. Plugin agents are namespaced `agentic-kit:<role>`.

## Customising

| I want to | Do this |
|---|---|
| Change a role's behaviour for one project | Create `.claude/agents/<role>.md` in the project (same `name`); project agents take precedence over plugin agents of the same name (verify with `/agents` after changing). |
| Change which model a role uses | Edit `model:` in your project's copy of the role file (defaults: `opus` for architect and reviewer, `inherit` for implementer and tester). |
| Forbid more paths in commits | Add extended regexes to `agentic.deny-paths`, one per line. |
| Protect a file from agent edits | Add `Edit(path)` and `Write(path)` to `permissions.deny` in `.claude/settings.json` and list it under Protected paths in `AGENTS.md`. |
| Loosen or tighten the shell guard | Edit the lists at the top of `scripts/guard_bash.py` in your fork; the project's `permissions` rules apply on top. |
| Use your own git hooks | Keep your `core.hooksPath` and call `.githooks/commit-msg` and `pre-commit` from it. |

## Repository layout

```
.claude-plugin/plugin.json        plugin manifest
.claude-plugin/marketplace.json   makes this repo installable as a marketplace
agents/                           architect, implementer, tester, reviewer, designer, ux-expert
skills/ui/SKILL.md                /agentic-kit:ui designer/UX loop
skills/ui/retrofuturism.md        house style, design system minimum, icon and checklist
skills/vision/SKILL.md            /agentic-kit:vision board distiller
skills/vision/VISION.template.md  template for docs/design-language/VISION.md
skills/workflow/SKILL.md          /agentic-kit:workflow playbook
skills/init/SKILL.md              /agentic-kit:init setup
hooks/hooks.json                  registers the Bash guard (PreToolUse)
scripts/guard-bash.sh, guard_bash.py   the guard
bin/agentic-init                  project setup (on PATH while the plugin is enabled)
bin/agentic-vision-scan           read-only vision board inventory (on PATH too)
template/                         files copied into projects: AGENTS.md, CLAUDE.md, settings.json, githooks/, agentic.deny-paths
tests/test.sh                     test suite
docs/                             architecture and guardrail reference
```

## Testing
`tests/test.sh` validates the plugin with `claude plugin validate`, checks 64 guard decisions plus fail-open behaviour, runs `agentic-init` (dry run, create, merge, idempotence, `--update`, hooksPath conflict, missing-heading report) in a scratch repo, runs `agentic-vision-scan` against a scratch board (scopes, overrides, reviewed state, read-only behaviour, control characters in names), and makes real commits to check the git hooks. It needs no network.

The guard was also checked end to end once, with `claude --plugin-dir`: a real Claude Code run attempting a commit with an attribution trailer was blocked by the hook with the guard's message.

## Troubleshooting
- **Agents do not appear:** run `/agents`; confirm the plugin is enabled (`claude plugin list`) and restart Claude Code after installing or updating.
- **The guard does not fire:** it needs `python3` on PATH and fails open without it. Organisations can restrict plugin hooks with managed settings; see [docs/GUARDRAILS.md](docs/GUARDRAILS.md).
- **Commits are not checked:** `core.hooksPath` is unset in this clone. Run `git config core.hooksPath .githooks`.
- **A commit was rejected for a file you really need to commit:** the pre-commit hook blocks `.env*`, keys, certificates and provisioning profiles, plus `agentic.deny-paths`. Remove the pattern if it is wrong for your project.
- **Hook conflicts with your own `core.hooksPath`:** call the kit's two hook files from your hooks.

## Limits
- The plugin cannot ship permission rules or an always-on `CLAUDE.md`; that is why the template and `agentic-init` exist.
- Hooks and rules guard agents. A person can bypass them (`git commit --no-verify`, editing settings).
- The guard matches command text with regular expressions. It sees through git global options (`-C`, `-c`, `--git-dir`, `--no-pager`, any `--long-option`), but quoting the command name, backslash-newline continuations, inline aliases, `eval`, command substitution and wrapper scripts still evade it; see [docs/GUARDRAILS.md](docs/GUARDRAILS.md). The project's permission rules and the git hooks are separate layers.
- No licence has been chosen yet; add a `LICENSE` file (or an SPDX `license` in `plugin.json`) before sharing the repo. `claude plugin validate --profile directory` fails without one, which only matters if you submit it to the public plugin directory.
- `bin/agentic-init` works in Claude Code but claude.ai does not accept plugins with a `bin/` folder; run `scripts`-style by path there if you ever need that.

## Versioning
Semantic versions in `.claude-plugin/plugin.json`; changes are listed in [CHANGELOG.md](CHANGELOG.md). Bump the version when you change the plugin so installed copies update.
