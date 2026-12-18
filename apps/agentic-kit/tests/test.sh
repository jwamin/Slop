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

# --- 5. agentic-vision-scan ---
vs="$here/bin/agentic-vision-scan"
vh="$tmp/vhome"; mkdir -p "$vh/.config/agentic-kit" "$tmp/vwork"
vrun() { (cd "$tmp/vwork" && HOME="$vh" XDG_CONFIG_HOME="$vh/.config" env -u AGENTIC_VISION_BOARD "$@"); }
vb="$tmp/board"; mkdir -p "$vb/_global/icons" "$vb/_global/fonts" "$vb/_global/palettes" "$vb/_global/refs" "$vb/proj1" "$vb/otherproj" "$vb/.hidden"
echo x > "$vb/_global/shot.png"; echo x > "$vb/_global/dupe.png"; echo y > "$vb/proj1/dupe.png"
echo '<svg/>' > "$vb/_global/icons/logo.svg"; echo '<svg/>' > "$vb/_global/plain.SVG"
echo f > "$vb/_global/fonts/Face.ttf"; echo '{}' > "$vb/_global/palettes/brand.json"
echo '- a' > "$vb/_global/refs/links.md"; echo n > "$vb/_global/notes.md"; echo z > "$vb/_global/blob.xyz"
echo h > "$vb/_global/.secret"; echo h > "$vb/_global/.DS_Store"; echo h > "$vb/.hidden/x.png"; echo h > "$vb/otherproj/o.png"
echo st > "$vb/_global/.photo.png.icloud"; ln -s "$vb/_global/shot.png" "$vb/_global/link.png"
echo l > "$vb/loose.png"
vj() { vrun "$vs" --board "$vb" --project proj1 --json "$@"; }
vq() { python3 -c 'import json,sys; d=json.load(sys.stdin); '"$1"; }
# board resolution and exit codes
vrun "$vs" --help >/dev/null && ok || fail "vision --help"
vrun "$vs" >/dev/null 2>&1; [ $? -eq 2 ] && ok || fail "vision no config should exit 2"
vrun "$vs" --board "$tmp/nope" >/dev/null 2>&1; [ $? -eq 3 ] && ok || fail "vision missing path should exit 3"
vrun "$vs" --board "$vb/loose.png" >/dev/null 2>&1; [ $? -eq 3 ] && ok || fail "vision file path should exit 3"
mkdir -p "$tmp/vb_env" "$tmp/vb_cfg" "$tmp/vb_arg"
echo "$tmp/vb_cfg" > "$vh/.config/agentic-kit/vision-board"
vrun "$vs" --json | vq 'sys.exit(d["board"]!="'"$tmp"'/vb_cfg")' && ok || fail "vision board from config file"
(cd "$tmp/vwork" && HOME="$vh" XDG_CONFIG_HOME="$vh/.config" AGENTIC_VISION_BOARD="$tmp/vb_env" "$vs" --json) | vq 'sys.exit(d["board"]!="'"$tmp"'/vb_env")' && ok || fail "vision env beats config"
(cd "$tmp/vwork" && HOME="$vh" XDG_CONFIG_HOME="$vh/.config" AGENTIC_VISION_BOARD="$tmp/vb_env" "$vs" --board "$tmp/vb_arg" --json) | vq 'sys.exit(d["board"]!="'"$tmp"'/vb_arg")' && ok || fail "vision --board beats env"
printf '\n~/vb_home\n' > "$vh/.config/agentic-kit/vision-board"; mkdir -p "$vh/vb_home"
vrun "$vs" | grep -q '^board: ~/vb_home' && ok || fail "vision ~ expansion / collapse"
rm "$vh/.config/agentic-kit/vision-board"
vrun "$vs" --board "$tmp/vb_arg" | grep -qi 'empty' && ok || fail "vision empty board not reported"
vrun "$vs" --board "$tmp/vb_arg" >/dev/null; [ $? -eq 0 ] && ok || fail "vision empty board exit"
# classification and scoping
kind() { vj | vq 'print([f["kind"] for f in d["files"] if f["path"]=="'"$1"'"][0])'; }
[ "$(kind shot.png)" = image ] && ok || fail "vision image kind"
[ "$(kind fonts/Face.ttf)" = font ] && ok || fail "vision font kind"
[ "$(kind palettes/brand.json)" = palette ] && ok || fail "vision palette kind"
[ "$(kind icons/logo.svg)" = icon ] && ok || fail "vision icon svg kind"
[ "$(kind plain.SVG)" = image ] && ok || fail "vision svg outside icons is image"
[ "$(kind refs/links.md)" = link ] && ok || fail "vision link kind"
[ "$(kind notes.md)" = doc ] && ok || fail "vision doc kind"
[ "$(kind blob.xyz)" = other ] && ok || fail "vision other kind"
vj | vq 'n=[f["path"] for f in d["files"]]; sys.exit(any(x.startswith(".") or "DS_Store" in x or "secret" in x or x=="x.png" for x in n))' && ok || fail "vision hidden files listed"
vj | vq 'f=[f for f in d["files"] if f["path"]=="photo.png"]; sys.exit(not (f and f[0]["downloaded"] is False and f[0]["kind"]=="image") or not d["not_downloaded"])' && ok || fail "vision icloud stub"
vj | vq 'sys.exit(d["skipped_projects"]!=["otherproj"] or any(f["path"]=="o.png" for f in d["files"]))' && ok || fail "vision other project skipped"
vj | vq 'g=[f for f in d["files"] if f["path"]=="dupe.png"]; sys.exit(sorted((f["scope"],f["overridden"]) for f in g)!=[("global",True),("project",False)] or d["overridden"]!=["dupe.png"])' && ok || fail "vision project overrides global"
vj | vq 'sys.exit(not any("link.png" in s for s in d["symlinks_skipped"]) or any(f["path"]=="link.png" for f in d["files"]))' && ok || fail "vision symlink skipped"
vj | vq 'sys.exit([f["scope"] for f in d["files"] if f["path"]=="loose.png"]!=["global"])' && ok || fail "vision loose root file is global"
vj | vq 'sys.exit(not all(k in d for k in "board project files counts not_downloaded removed skipped_projects symlinks_skipped truncated".split()) or d["truncated"] is not False or d["counts"]["image"]<3)' && ok || fail "vision json keys"
if command -v fc-scan >/dev/null; then
  cp /System/Library/Fonts/Supplemental/Arial.ttf "$vb/_global/fonts/Face.ttf" 2>/dev/null || cp "$(fc-list : file | head -1 | sed 's/: *$//')" "$vb/_global/fonts/Face.ttf" 2>/dev/null
  vj | vq 'f=[f for f in d["files"] if f["path"]=="fonts/Face.ttf"][0]; sys.exit(not f["family"] if f["size"]>10 else 0)' && ok || fail "vision font family via fc-scan"
else echo "NOTE: fc-scan not found; skipping vision font family test"; fi
# reviewed state
vr="$tmp/reviewed"
printf 'global/shot.png\t%s\nglobal/notes.md\t999\nglobal/gone.png\t3\n' "$(wc -c < "$vb/_global/shot.png" | tr -d ' ')" > "$vr"
vj --reviewed "$vr" | vq 's={f["path"]:f["status"] for f in d["files"] if f["scope"]=="global"}; sys.exit(s["shot.png"]!="unchanged" or s["notes.md"]!="changed" or s["blob.xyz"]!="new" or d["removed"]!=["global/gone.png"])' && ok || fail "vision reviewed new/changed/unchanged/removed"
vj --reviewed "$tmp/none" | vq 'sys.exit(any(f["status"]!="new" for f in d["files"]))' && ok || fail "vision missing reviewed file means all new"
# read-only and emit-reviewed
before=$(cd "$vb" && find . | sort; cd "$tmp/vwork" && find . | sort)
em=$(vrun "$vs" --board "$vb" --project proj1 --emit-reviewed)
after=$(cd "$vb" && find . | sort; cd "$tmp/vwork" && find . | sort)
[ "$before" = "$after" ] && ok || fail "vision scan wrote files"
echo "$em" | grep -qP '^global/shot\.png\t\d+$' 2>/dev/null || echo "$em" | grep -q "^global/shot.png$(printf '\t')[0-9][0-9]*$" && ok || fail "vision emit-reviewed format"
! echo "$em" | grep -q 'photo' && [ "$(echo "$em" | sort)" = "$em" ] && ok || fail "vision emit-reviewed excludes stubs / sorted"
vrun "$vs" --board "$vb" --project proj1 --json >/dev/null; vrun "$vs" --board "$vb" --project proj1 >/dev/null
after=$(cd "$vb" && find . | sort; cd "$tmp/vwork" && find . | sort)
[ "$before" = "$after" ] && ok || fail "vision text/json scan wrote files"
# control characters in names
cb="$tmp/cboard"; mkdir "$cb"; touch "$cb/$(printf 'bad\033[31mname.png')"
vrun "$vs" --board "$cb" | LC_ALL=C grep -q "$(printf '\033')" && fail "vision control char in text output" || ok
vrun "$vs" --board "$cb" | grep -q 'bad.*name.png' && ok || fail "vision cleaned name missing"
cd "$proj"

# --- vision docs and release metadata ---
check "template Design language line" grep -q '^- Design language: docs/design-language/VISION.md' "$here/template/AGENTS.md"
check "vision skill exists" test -f "$here/skills/vision/SKILL.md"
check "vision template exists" test -f "$here/skills/vision/VISION.template.md"
check "README mentions agentic-vision-scan" grep -q 'agentic-vision-scan' "$here/README.md"
pv=$(python3 -c 'import json,sys;print(json.load(open(sys.argv[1])).get("version",""))' "$here/.claude-plugin/plugin.json")
mv=$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print(d.get("version") or d["plugins"][0].get("version",""))' "$here/.claude-plugin/marketplace.json")
{ [ -z "$mv" ] || [ "$pv" = "$mv" ]; } && ok || fail "plugin.json and marketplace.json versions differ"

echo "passed: $passes, failed: $fails"
[ $fails -eq 0 ]
