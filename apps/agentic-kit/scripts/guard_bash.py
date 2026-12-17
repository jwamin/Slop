"""PreToolUse guard for Bash calls; see guard-bash.sh and docs/GUARDRAILS.md."""
import json, re, sys

try:
    cmd = (json.load(sys.stdin).get("tool_input") or {}).get("command") or ""
except Exception:
    sys.exit(0)

F = re.I

DENY = [
    (r"\bgit\s+push\b[^;&|\n]*(\s--force\b|\s--force-with-lease\b|\s-f\b|\s\+\S)",
     "force pushes are not allowed (guardrail)"),
    (r"\bgh\s+repo\s+delete\b", "deleting repositories is not allowed (guardrail)"),
    (r"\brm\s+-[a-zA-Z]*[rR][a-zA-Z]*\s+(?:-[a-zA-Z]+\s+)*(?:/|~)(?=[\s*/]|$)",
     "recursive delete of / or ~ is not allowed (guardrail)"),
    (r"\bgit\s+commit\b[\s\S]*(co-authored-by:[^\n]*(claude|anthropic)|claude-session:|generated with \[?claude)",
     "commit messages must not carry Claude attribution (guardrail)"),
    (r"\bgh\s+pr\s+(create|edit)\b[\s\S]*generated with \[?claude",
     "PR descriptions must not carry Claude attribution (guardrail)"),
]
ASK = [
    (r"\bgit\s+(push|merge|rebase)\b", "pushing, merging and rebasing need the user's explicit say-so"),
    (r"\bgit\s+reset\s+--hard\b", "git reset --hard discards work"),
    (r"\bgit\s+branch\s+-D\b", "force-deleting a branch needs confirmation"),
    (r"\bgit\s+tag\s+-d\b", "deleting a tag needs confirmation"),
    (r"\bgit\s+worktree\s+remove\b", "removing a worktree needs confirmation"),
]

def answer(decision, reason):
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": decision,
        "permissionDecisionReason": "agentic-kit: " + reason}}))
    sys.exit(0)

for pat, why in DENY:
    if re.search(pat, cmd, F):
        answer("deny", why)
for pat, why in ASK:
    if re.search(pat, cmd, F):
        answer("ask", why)
