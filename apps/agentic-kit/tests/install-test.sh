#!/usr/bin/env bash
# Installs the kit into a scratch project as a real submodule and checks the result.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t GIT_TEMPLATE_DIR="$tmp/notemplates"
mkdir "$tmp/notemplates"
fail() { echo "FAIL: $*" >&2; exit 1; }

# kit as its own repo (a copy of the working tree, committed)
mkdir "$tmp/kit"; (cd "$here" && tar --exclude=.git -cf - .) | tar -xf - -C "$tmp/kit"
git -C "$tmp/kit" init -q -b main && git -C "$tmp/kit" add -A && git -C "$tmp/kit" commit -q -m "kit"

mkdir "$tmp/proj"; cd "$tmp/proj"; git init -q -b main
mkdir .claude && echo '{"permissions":{"deny":["Edit(Secret.txt)"],"allow":["Bash(ls)"]},"model":"x"}' > .claude/settings.json
git -c protocol.file.allow=always submodule add -q "$tmp/kit" .agentic

.agentic/install.sh >/dev/null
for a in architect implementer tester reviewer; do
  [ -L .claude/agents/$a.md ] && [ -f .claude/agents/$a.md ] || fail "agent link $a"
done
python3 - <<'PY' || fail "settings merge"
import json
s = json.load(open(".claude/settings.json"))
assert "Edit(Secret.txt)" in s["permissions"]["deny"], "project deny lost"
assert "Bash(ls)" in s["permissions"]["allow"], "project allow lost"
assert "Bash(git push --force*)" in s["permissions"]["deny"], "kit deny missing"
assert "Bash(git push*)" in s["permissions"]["ask"], "kit ask missing"
assert s["model"] == "x", "unrelated key lost"
PY
[ "$(git config core.hooksPath)" = ".agentic/githooks" ] || fail "hooksPath"
grep -q "@.agentic/AGENTS.base.md" CLAUDE.md || fail "CLAUDE.md import"
grep -q ".agentic/AGENTS.base.md" AGENTS.md || fail "AGENTS.md reference"

# idempotent
before=$(cat .claude/settings.json; ls -l .claude/agents)
.agentic/install.sh >/dev/null
[ "$before" = "$(cat .claude/settings.json; ls -l .claude/agents)" ] || fail "not idempotent"

# hooks
echo hi > a.txt; git add a.txt
git commit -q -m "plain message" || fail "plain commit blocked"
echo hi >> a.txt; git add a.txt
if git commit -q -m "x

Co-Authored-By: Claude <noreply@anthropic.com>" 2>/dev/null; then fail "attribution allowed"; fi
echo K > .env; git add .env
if git commit -q -m "env" 2>/dev/null; then fail ".env allowed"; fi
git rm -q --cached .env; rm .env
echo '# project patterns
(^|/)build/' > agentic.deny-paths
mkdir build; echo b > build/o.bin; git add build/o.bin
if git commit -q -m "b" 2>/dev/null; then fail "deny-paths ignored"; fi
git rm -q --cached build/o.bin
git add a.txt agentic.deny-paths && git commit -q -m "ok again" || fail "clean commit blocked after deny-paths"
echo "PASS"
