"""PreToolUse guard for Bash calls; see guard-bash.sh and docs/GUARDRAILS.md."""
import json, re, sys

try:
    cmd = (json.load(sys.stdin).get("tool_input") or {}).get("command") or ""
except Exception:
    sys.exit(0)

F = re.I

# `git` plus any global options, up to and including the whitespace before the subcommand.
# A value is a run of word pieces: double-quoted, single-quoted, backslash-escaped or bare.
_V = r"""(?:"(?:[^"\\]|\\.)*"|'[^']*'|\\.|[^\s"'\\])+"""
GIT = (r"\bgit(?:\s+(?:-[Cc]\s+" + _V
       + r"|--(?:git-dir|work-tree|namespace|attr-source|config-env|super-prefix)(?:=|\s+)" + _V
       # any other --long-opt[=value]; the value-taking names are excluded so the branches never overlap
       + r"|--(?!(?:git-dir|work-tree|namespace|attr-source|config-env|super-prefix)(?![\w-]))[a-z][a-z-]*(?:=" + _V + r")?"
       + r"|-p"
       + r"))*\s+")

DENY = [
    (GIT + r"push\b[^;&|\n]*(\s--force\b|\s--force-with-lease\b|\s-f\b|\s\+\S)",
     "force pushes are not allowed (guardrail)"),
    (r"\bgh\s+repo\s+delete\b", "deleting repositories is not allowed (guardrail)"),
    (r"\brm\s+-[a-zA-Z]*[rR][a-zA-Z]*\s+(?:-[a-zA-Z]+\s+)*(?:/|~)(?=[\s*/]|$)",
     "recursive delete of / or ~ is not allowed (guardrail)"),
    (GIT + r"commit\b[\s\S]*(co-authored-by:[^\n]*(claude|anthropic)|claude-session:|generated with \[?claude)",
     "commit messages must not carry Claude attribution (guardrail)"),
    (r"\bgh\s+pr\s+(create|edit)\b[\s\S]*generated with \[?claude",
     "PR descriptions must not carry Claude attribution (guardrail)"),
]
ASK = [
    (GIT + r"(push|merge|rebase)\b", "pushing, merging and rebasing need the user's explicit say-so"),
    (GIT + r"reset\s+--hard\b", "git reset --hard discards work"),
    (GIT + r"branch\b[^;&|\n]*\s(?-i:-[a-zA-Z]*D[a-zA-Z]*)(?=\s|$)", "force-deleting a branch needs confirmation"),
    (GIT + r"branch\b(?=[^;&|\n]*\s(?-i:--del\w*|-[a-z]*d[a-z]*)(?=\s|$))"
           r"(?=[^;&|\n]*\s(?-i:--forc\w*|-[a-z]*f[a-z]*)(?=\s|$))", "force-deleting a branch needs confirmation"),
    (GIT + r"tag\s+(?-i:-d)\b", "deleting a tag needs confirmation"),
    (GIT + r"worktree\s+remove\b", "removing a worktree needs confirmation"),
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
