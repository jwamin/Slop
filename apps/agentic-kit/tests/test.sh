#!/usr/bin/env bash
# agentic-kit tests: plugin validation, the Bash guard, agentic-init, and the git hooks.
#   tests/test.sh
set -uo pipefail
here=$(cd "$(dirname "$0")/.." && pwd -P)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
export GIT_TEMPLATE_DIR="$tmp/notemplates"; mkdir "$tmp/notemplates"
fails=0; passes=0
ok()   { passes=$((passes+1)); }
fail() { fails=$((fails+1)); echo "FAIL: $*" >&2; }
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then ok; else fail "$name"; fi; }

# --- 1. plugin validation (needs the claude CLI) ---
if command -v claude >/dev/null; then
  check "claude plugin validate" claude plugin validate "$here"
else echo "skip: claude CLI not found, plugin validation not run"; fi

# --- 2. Bash guard ---
decision() { # prints deny|ask|none for a command string
  python3 -c 'import json,sys;print(json.dumps({"tool_input":{"command":sys.argv[1]}}))' "$1" \
   | "$here/scripts/guard-bash.sh" \
   | python3 -c 'import json,sys;t=sys.stdin.read();print(json.loads(t)["hookSpecificOutput"]["permissionDecision"] if t else "none")'
}
expect() { local want=$1 cmd=$2 got; got=$(decision "$cmd"); [ "$got" = "$want" ] && ok || fail "guard: '$cmd' -> $got, wanted $want"; }
expect deny "git push --force origin main"
expect deny "git push origin main --force-with-lease"
expect deny "git push -f"
expect deny "git push origin +main"
expect deny "gh repo delete owner/name --yes"
expect deny "rm -rf /"
expect deny "rm -rf ~/Documents"
expect deny "git commit -m x -m 'Co-Authored-By: Claude Sonnet <noreply@anthropic.com>'"
expect deny "git commit -m \"\$(cat <<'M'
msg

Claude-Session: https://example
M
)\""
expect deny "gh pr create --body 'Generated with [Claude Code](https://claude.com/claude-code)'"
expect ask  "git push -u origin main"
expect ask  "git merge task/foo"
expect ask  "git rebase main"
expect ask  "git reset --hard HEAD~1"
expect ask  "git branch -D old"
expect ask  "git tag -d v1"
expect ask  "git worktree remove ../wt"
expect deny "git -C /x push --force origin main"
expect deny "git -c core.x=y push -f origin main"
expect deny "git -C /x commit -m 'x' -m 'Co-Authored-By: Claude <a@b>'"
expect deny "git --git-dir=/x/.git --work-tree=/x push --force"
expect deny "git -C \"/path with space\" push -f"
expect ask  "git -C /x push origin main"
expect ask  "git --no-pager push origin main"
expect ask  "git -C /x reset --hard HEAD~1"
expect ask  "git -C /x branch -D old"
expect ask  "git --git-dir /x/.git merge main"
expect ask  "git -C ../wt -c a=b worktree remove ../wt"
expect none "git -C /x log"
expect none "git -C /x status"
expect none "git -C /x commit -m 'Fix the thing'"
expect none "git --no-pager diff"
expect none "git -C /x log --grep push"
expect none "git branch -d old"
expect none "git tag -D v1"
expect deny "git --no-advice push -f"
expect deny "git --attr-source=HEAD push -f"
expect deny 'git -C "$WT"/sub push -f'
expect deny 'git -C x"y z" push --force'
expect deny 'git -C /path\ with\ space push -f'
expect deny "git --work-tree=\"/a b\" push -f"
expect ask  "git branch -d -f old"
expect ask  "git branch -d --force old"
expect ask  "git branch --delete --force old"
expect ask  "git branch -Df old"
expect ask  "git branch -df old"
expect ask  "git branch -fd old"
expect none "git branch --delete old"
expect deny "git --attr-source HEAD push -f"
expect deny "git --config-env a.b=HOME push -f"
expect deny "git --config-env=a.b=HOME push -f"
expect deny "git --super-prefix sub/ push -f"
expect ask  "git branch --del --force old"
expect ask  "git branch --delete --forc old"
expect none "git branch --contains D1"
expect none "git branch -vv"
expect none "git branch --list 'Dev*'"
expect none "git branch -m old New"
expect none "git branch feature-D"
expect none "git branch --format '%(refname)' --delete-nothing-x"
t0=$SECONDS; got=$(decision "git $(printf -- '--git-dir %.0s' $(seq 40))x"); [ $((SECONDS-t0)) -le 1 ] && ok || fail "guard slow on repeated --git-dir ($got)"
expect none "git status"
expect none "git commit -m 'Fix the thing'"
expect none "rm -rf /tmp/scratch"
expect none "ls -la"
[ -z "$(echo 'not json' | "$here/scripts/guard-bash.sh")" ] && ok || fail "guard prints nothing on bad input"
echo 'not json' | "$here/scripts/guard-bash.sh" >/dev/null && ok || fail "guard fails open (exit 0) on bad input"

# --- 3. agentic-init ---
proj="$tmp/proj"; mkdir "$proj"; cd "$proj" && git init -q -b main
mkdir .claude
echo '{"model":"x","permissions":{"allow":["Bash(ls)"],"deny":["Edit(Secret.txt)"]}}' > .claude/settings.json

"$here/bin/agentic-init" --dry-run >/dev/null
[ ! -e AGENTS.md ] && [ ! -d .githooks ] && [ -z "$(git config core.hooksPath)" ] && ok || fail "dry-run changed things"

"$here/bin/agentic-init" >/dev/null || fail "agentic-init failed"
for f in AGENTS.md CLAUDE.md agentic.deny-paths .githooks/commit-msg .githooks/pre-commit; do check "created $f" test -e "$f"; done
check "hooks executable" test -x .githooks/commit-msg -a -x .githooks/pre-commit
[ "$(git config core.hooksPath)" = ".githooks" ] && ok || fail "hooksPath"
python3 - <<'PY' && ok || fail "settings merge"
import json
s = json.load(open(".claude/settings.json"))
p = s["permissions"]
assert s["model"] == "x"
assert "Bash(ls)" in p["allow"] and "Edit(Secret.txt)" in p["deny"]
assert "Bash(git push --force*)" in p["deny"] and "Bash(git push*)" in p["ask"]
PY
grep -q "agentic-kit:architect" CLAUDE.md && ok || fail "CLAUDE.md mentions agents"

snapshot() { cat .claude/settings.json AGENTS.md CLAUDE.md .githooks/*; }
before=$(snapshot); "$here/bin/agentic-init" >/dev/null; [ "$before" = "$(snapshot)" ] && ok || fail "not idempotent"

echo "# my edit" >> AGENTS.md; echo "# local tweak" >> .githooks/pre-commit
"$here/bin/agentic-init" >/dev/null
grep -q "my edit" AGENTS.md && grep -q "local tweak" .githooks/pre-commit && ok || fail "overwrote user edits without --update"
"$here/bin/agentic-init" --update >/dev/null
grep -q "my edit" AGENTS.md && ! grep -q "local tweak" .githooks/pre-commit && ok || fail "--update semantics"
git config core.hooksPath other; out=$("$here/bin/agentic-init"); echo "$out" | grep -q "NOTE" && [ "$(git config core.hooksPath)" = "other" ] && ok || fail "hooksPath conflict handling"
git config core.hooksPath .githooks

# agentic-init: contract-heading check on an existing AGENTS.md
hp="$tmp/headings"; mkdir "$hp"; cd "$hp" && git init -q -b main
printf '# X\n\n## Build, test, run\n- t\n\n## Shared files\n- a\n' > AGENTS.md
cp AGENTS.md "$tmp/agents.orig"
for flag in "" "--dry-run"; do
  out=$("$here/bin/agentic-init" $flag); rc=$?
  [ $rc -eq 0 ] && ok || fail "heading check exit status ($flag)"
  echo "$out" | grep -q 'missing .*"## Protected paths"' && echo "$out" | grep -q 'missing .*"## Rules that are easy to break"' && ok || fail "missing headings not reported ($flag)"
  ! echo "$out" | grep 'missing' | grep -qE 'Build, test, run|Shared files' && ok || fail "present headings reported missing ($flag)"
  cmp -s AGENTS.md "$tmp/agents.orig" && ok || fail "AGENTS.md modified ($flag)"
done
fp="$tmp/freshh"; mkdir "$fp"; cd "$fp" && git init -q -b main
out=$("$here/bin/agentic-init"); ! echo "$out" | grep -q '^missing' && ! echo "$out" | grep -q '^note' && ok || fail "fresh template flagged"
out=$("$here/bin/agentic-init"); ! echo "$out" | grep -q '^missing' && ok || fail "template rerun flagged"
vp="$tmp/variants"; mkdir "$vp"; cd "$vp" && git init -q -b main
printf '### build, test, run\n# SHARED FILES\n#### protected paths\n## Rules that are easy to break\n' > AGENTS.md
out=$("$here/bin/agentic-init" --dry-run); ! echo "$out" | grep -q '^missing' && ok || fail "case/level variants not accepted"
cd "$proj"

# --- 4. git hooks via real commits ---
echo hi > a.txt; git add a.txt
git commit -q -m "plain message" && ok || fail "plain commit blocked"
echo hi >> a.txt; git add a.txt
git commit -q -m "x" -m "Co-Authored-By: Claude <noreply@anthropic.com>" 2>/dev/null && fail "attribution allowed" || ok
echo K > .env; git add .env
git commit -q -m "env" 2>/dev/null && fail ".env allowed" || ok
git rm -q --cached .env; rm .env
echo '(^|/)build/' >> agentic.deny-paths
mkdir build; echo b > build/o.bin; git add build/o.bin
git commit -q -m "b" 2>/dev/null && fail "deny-paths ignored" || ok
git rm -q --cached build/o.bin
git add a.txt agentic.deny-paths && git commit -q -m "clean again" && ok || fail "clean commit blocked"

echo "passed: $passes, failed: $fails"
[ $fails -eq 0 ]
