# slop

> *There is nothing so useless as doing efficiently that which should not be done at all.*
>
> — Peter Drucker, "Managing for Business Effectiveness", *Harvard Business Review* (1963)

My AI vibe-coded projects in one repo. Each lives in `apps/<name>/` with its own README and its history.

| Project | What it is |
| --- | --- |
| [agentic-kit](apps/agentic-kit) | Claude Code plugin for role-based, parallel agent workflows with guardrails |
| [cleaned-my-tv](apps/cleaned-my-tv) | Debloating a Sony Google TV with CleanYourTV: package lists, launcher config, restore backups (identifiers redacted) |
| [dlam](apps/dlam) | Electron desktop shell for DLAM |
| [field-remote](apps/field-remote) | SwiftUI BLE MIDI remote for Teenage Engineering field gear |
| [getaway](apps/getaway) | Procedural terrain explorer in Metal for macOS, iOS and visionOS |
| [horizon-drive](apps/horizon-drive) | Arcade road racer in Rust |
| [jossy.tools](apps/jossy.tools) | Small AI helpers for executive function, on Apple platforms |
| [KaraOkay](apps/KaraOkay) | iPhone mic monitor for Apple Music's Sing mode |
| [marathon-voice-comms](apps/marathon-voice-comms) | Stream Deck plugin for push-to-talk and muting in Marathon |
| [n8n-container](apps/n8n-container) | n8n on macOS with Apple `container`, plus a desktop window |
| [pathways-explorer](apps/pathways-explorer) | GTK4 browser for the maps, monsters and dialogue of your own copy of Pathways Into Darkness |
| [polyvinyl](apps/polyvinyl) | Split vinyl WAV rips into tracks with MusicBrainz titles |
| [Shirty](apps/Shirty) | T-shirt designer for iPhone, iPad and Mac |
| [te-tool](apps/te-tool) | Electron wrapper for Teenage Engineering web apps |
| [vrr-discord-plugin](apps/vrr-discord-plugin) | Scheduled Discord reminder for a cat rescue's vet records |

## How to use a monorepo

A monorepo is one git repository that holds many projects. There is one clone, one history and one set of branches. Each project is just a folder, and you work in it as you would in a normal repo.

### Get it

```sh
git clone git@github.com:jwamin/slop.git
cd slop
```

`cleaned-my-tv` includes a git submodule (a pinned copy of another repo). Clone with `--recurse-submodules`, or run `git submodule update --init` afterwards, to fetch it. Every other project is plain files.

### Check out just one project

If you only want one project, a partial clone with a sparse checkout downloads and shows only that folder:

```sh
git clone --filter=blob:none --sparse git@github.com:jwamin/slop.git
cd slop
git sparse-checkout set apps/Shirty
```

- Only `apps/Shirty/` (plus the root files) appears on disk. Other projects' file contents are never downloaded.
- `git log -- apps/Shirty` still shows that project's history.
- Add another project with `git sparse-checkout add apps/polyvinyl`, switch with `git sparse-checkout set apps/polyvinyl`, and see what's checked out with `git sparse-checkout list`.
- Get everything again with `git sparse-checkout disable`.
- For `cleaned-my-tv`, also run `git submodule update --init apps/cleaned-my-tv/upstream/cleanyourtv`.
- Commits, pushes and branches still apply to the whole repo, and git has no per-project permissions.

### Work on one project

Go into the project's folder and follow its own README. You don't need to touch the rest.

```sh
cd apps/Shirty        # or any project from the table
```

Quick start by project type (the project's README has the details and requirements):

| Type | Projects | How to start |
| --- | --- | --- |
| Xcode (Swift) | Shirty, KaraOkay, getaway, jossy.tools, field-remote, polyvinyl | `open apps/<name>/*.xcodeproj`, then press Run |
| Electron | dlam, te-tool | `cd apps/<name> && npm install && npm start` |
| Stream Deck plugin | marathon-voice-comms | `cd apps/marathon-voice-comms && npm install && npm run build` |
| Rust | horizon-drive | `cd apps/horizon-drive && cargo run` |
| Python | vrr-discord-plugin | see its README (needs secrets and a schedule) |
| Other | agentic-kit (Claude Code plugin), n8n-container, cleaned-my-tv (notes and ADB scripts; needs your own `TV_HOST`) | see each README |

### Save your changes

Commit as normal from anywhere in the repo. It's handy to start the message with the project name, so the history reads clearly.

```sh
git add apps/Shirty
git commit -m "Shirty: fix export"
git push
```

### See one project's history

```sh
git log --oneline -- apps/Shirty     # commits that touched this project
git log -p -- apps/Shirty/README.md  # history of a single file
```

### Branches

`main` is the shared line of work for all projects. Unmerged work from the old separate repos is on branches named `<project>/<branch>`:

```sh
git branch -r                         # list them
git switch Shirty/integration/styles  # work on one
```

Keep branches to one project each where you can, so merges stay simple.

### Add a new project

```sh
mkdir apps/my-new-thing
# put the code there, with its own README and .gitignore
git add apps/my-new-thing
git commit -m "Add my-new-thing"
```

To bring in an existing repo and keep its history, ask Claude Code to import it into `apps/<name>`. The 13 projects here were imported this way.

### Working with Claude Code

Run `claude` from the repo root, or from inside a project folder to keep it focused on that project. Each project may have its own `AGENTS.md` with build and test notes, and the root `AGENTS.md` covers the repo as a whole.

### Where the history lives

There is one `.git` folder, at the repo root. The folders under `apps/` have no `.git` of their own.

- **One shared history.** Every project's commits and branches are stored in that single `.git`. Each project's history is kept intact and joined to `main` by an "Import <name>" merge commit, so plain `git log` shows the projects interleaved by date. Use `git log -- apps/<name>` to see one.
- **Git commands apply to the whole repo.** Running `git status` or `git commit` inside `apps/Shirty/` still works on the one shared repo, and `git log .` limits the output to that folder.
- **The original repos are separate.** They were archived on GitHub, and any local clone of one has its own `.git` and no link to this repo. Make changes here, not there.
- **The submodule is the exception.** `apps/cleaned-my-tv/upstream/cleanyourtv` is its own repo. Git keeps its data in `.git/modules/` and records only which commit this repo points at.

### Good to know

- The original repos still exist and are unchanged. This repo is now the home for new work, so don't commit to both.
- Each project keeps its own dependencies (`node_modules`, `target`, build folders). They're ignored by the project's `.gitignore`, so they won't be committed.
- Submodules live at their full path (`apps/cleaned-my-tv/upstream/cleanyourtv`), and `.gitmodules` sits at the repo root. Only add one when you need a pinned dependency you don't want to copy in.
- GitHub Actions workflows and git hooks inside `apps/*` are not active from this repo's root. Move a workflow to `.github/workflows/` at the root to enable it, and add `paths:` filters so it only runs for its own project.

## Licence

[MIT](LICENSE), except where a project says otherwise.
