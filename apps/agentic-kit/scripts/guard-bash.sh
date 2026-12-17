#!/bin/sh
# PreToolUse hook for Bash calls. Reads the hook JSON on stdin and answers with a
# permission decision: deny (never allowed), ask (needs the user's confirmation), or
# nothing (no opinion; normal permission rules apply). Fails open: if anything goes
# wrong it prints nothing and exits 0, because the project's .claude/settings.json
# and git hooks are the other enforcement layers (see docs/GUARDRAILS.md).
command -v python3 >/dev/null 2>&1 || exit 0
exec python3 "$(dirname "$0")/guard_bash.py"
