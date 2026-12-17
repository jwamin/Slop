#!/usr/bin/env bash
# Wire this kit into the project that contains it. Run from anywhere inside the project:
#   .agentic/install.sh [--dry-run]
# Idempotent: safe to re-run after updating the submodule.
set -euo pipefail

dry=0; [ "${1:-}" = "--dry-run" ] && dry=1
kit=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
root=$(git -C "$kit/.." rev-parse --show-toplevel)   # project that contains the kit
[ "$kit" != "$root" ] || { echo "install.sh: run it from a project that includes the kit (e.g. as .agentic)" >&2; exit 1; }
rel() { python3 -c 'import os,sys; print(os.path.relpath(sys.argv[1], sys.argv[2]))' "$1" "$2"; }
kitrel=$(rel "$kit" "$root")
run() { if [ $dry -eq 1 ]; then echo "[dry-run] $*"; else "$@"; fi; }

echo "kit: $kitrel   project: $root"

# 1. Agents: symlink each into .claude/agents
run mkdir -p "$root/.claude/agents"
for f in "$kit"/agents/*.md; do
  name=$(basename "$f")
  link="$root/.claude/agents/$name"
  want=$(rel "$f" "$root/.claude/agents")
  if [ -L "$link" ] && [ "$(readlink "$link")" = "$want" ]; then
    echo "ok      .claude/agents/$name"
  elif [ -e "$link" ] || [ -L "$link" ]; then
    echo "SKIPPED .claude/agents/$name exists and is not this kit's link (project override?)"
  else
    run ln -s "$want" "$link"; echo "linked  .claude/agents/$name"
  fi
done

# 2. Settings: union the kit's permission rules into .claude/settings.json (never removes anything)
settings="$root/.claude/settings.json"
if [ $dry -eq 0 ]; then
  python3 - "$kit/settings.base.json" "$settings" <<'PY'
import json, os, sys
base = json.load(open(sys.argv[1]))
path = sys.argv[2]
cur = json.load(open(path)) if os.path.exists(path) else {}
perms = cur.setdefault("permissions", {})
added = 0
for kind, rules in base.get("permissions", {}).items():
    lst = perms.setdefault(kind, [])
    for r in rules:
        if r not in lst:
            lst.append(r); added += 1
with open(path, "w") as f:
    json.dump(cur, f, indent=2); f.write("\n")
print(f"settings: {added} rule(s) added to .claude/settings.json")
PY
else
  echo "[dry-run] merge $kit/settings.base.json into $settings"
fi

# 3. Git hooks
current=$(git -C "$root" config --local core.hooksPath || true)
if [ -z "$current" ]; then
  run git -C "$root" config core.hooksPath "$kitrel/githooks"; echo "hooks:   core.hooksPath = $kitrel/githooks"
elif [ "$current" = "$kitrel/githooks" ]; then
  echo "ok      core.hooksPath"
else
  echo "NOTE    core.hooksPath is '$current'. Call $kitrel/githooks/commit-msg and pre-commit from your hooks to keep the guardrails."
fi

# 4. AGENTS.md / CLAUDE.md
for t in AGENTS.md CLAUDE.md; do
  dest="$root/$t"
  if [ ! -e "$dest" ]; then
    if [ $dry -eq 0 ]; then sed "s#__KIT__#$kitrel#g" "$kit/templates/$t" > "$dest"; fi
    echo "created $t (from template; fill in the TODOs)"
  elif grep -q "$kitrel/AGENTS.base.md" "$dest"; then
    echo "ok      $t references the kit"
  else
    echo "TODO    add a reference to $kitrel/AGENTS.base.md in $t (CLAUDE.md: a line '@$kitrel/AGENTS.base.md')"
  fi
done
echo "done. Commit .gitmodules, $kitrel, .claude/ and the AGENTS/CLAUDE files."
