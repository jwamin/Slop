# AGENTS.md

This repo records the CleanYourTV setup of one TV (a Sony XR-48A90K, Google TV 12): the backups, the
packages disabled, the launcher config and what is still to do. Read [README.md](README.md) first: it has the
TV's details, the history, the gotchas found on this set and the open to-do list.

## Layout

| Path | What |
|---|---|
| `upstream/cleanyourtv/` | Git submodule of the `jwamin/cleanyourtv` fork (itself a fork of the public upstream), pinned to the commit used. Run `git submodule update --init` after cloning. Its `AGENTS.md` and `PROMPT.md` are the rules for working on the TV: follow them. Use its `tools/` and `launcher/`; don't write replacements. |
| `theme/config.json` | Launcher theme overlay for this TV (`volume_pauses_filter`). Push with the submodule's `tools/theme.sh ../../theme`; no rebuild. |
| `launcher/config.patch` | This TV's changes to `launcher/app/src/main/res/values/config.xml`. `git apply` it inside the submodule before building; `launcher/config.xml` is the full file for reference. |
| `lists/` | `batch1-6.txt` as applied, `applied.txt` (all of them, a valid `disable.sh`/`restore.sh`/`check.py` list), `disabled-*.txt` snapshots of `pm list packages -d`. |
| `backup/` | The untouched TV's state from before any change. Never overwrite it; add a new dated folder for a later snapshot. |
| `recovery/` | Records `tools/disable.sh` wrote to `~/.cleanyourtv/`. |
| `shots/` | Screenshots from the TV. |

## Rules

- **Redacted data.** Identifiers in `backup/` and `recovery/` are replaced with `REDACTED_*` / `<tv-ip>` placeholders.
  Keep it that way: never commit a real serial, Android ID, MAC/Bluetooth address, IP, Wi-Fi name, local path
  or ADB key. Redact before committing any new snapshot.
  This differs from upstream's `AGENTS.md`, which keeps `backup/` and `shots/` out of git: here the redacted snapshots are committed on purpose.
- **Upstream safety rules apply**: disable, never uninstall; small batches with a screenshot between; Home
  guard; ask before anything in regular use. See `upstream/cleanyourtv/AGENTS.md`.
- **Don't change the submodule's tracked files in a commit.** Apply `launcher/config.patch` locally to build,
  and when the config changes, regenerate the patch (`git -C upstream/cleanyourtv diff -- launcher/app/src/main/res/values/config.xml > launcher/config.patch`)
  and copy the full file to `launcher/config.xml`. Then `git -C upstream/cleanyourtv checkout -- .` so the
  submodule stays clean at its pinned commit.
- **Keep the record current.** Every change on the TV goes into `lists/` (a new `batchN.txt` and `applied.txt`)
  and the README's history and to-do list, in the same commit. Use dates, not "today".
- **Updating upstream**: sync the fork (`gh repo sync jwamin/cleanyourtv`), then from the repository root run `git submodule update --remote apps/cleaned-my-tv/upstream/cleanyourtv`, then check `launcher/config.patch` still applies
  and the `examples/sony-bravia-4k-vh21-us` header for new findings, then commit the submodule bump.
- The TV's address comes from the `TV_HOST` environment variable (shell or a git-ignored `.env`), never from a file in the repo. It listens on port 5555 when Network debugging is on. If it
  doesn't answer, the person has to switch Network debugging on and accept the prompt on the TV.
- At the end of a session, close ADB as upstream `PROMPT.md` describes and record that in the README.
