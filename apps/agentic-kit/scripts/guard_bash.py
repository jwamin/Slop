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

# Start of a command: line start or after ; & | ( ` newline, then optional wrappers/env assignments,
# then an optional directory part (so /usr/bin/curl counts). Each wrapper ends in \s+, so there is no overlap.
CMDPOS = (r"(?:^|[;&|(`\n])\s*(?:(?:\w+=\S*|env|exec|command|time|nohup|nice|xargs|then|do|else|timeout\s+\S+)\s+)*"
          r"(?:\S*/)?")
# rm targets that wipe the working tree, its parent, the home directory or everything: . .. ./ ./* * ~ ~/ $HOME
RM_TARGET = r"""["']?(?:\.{1,2}/?\*?|\*|~/?\*?|\$\{?HOME\}?/?\*?)["']?(?=\s|[;&|)]|$)"""
RM_R = r"(?:-[a-zA-Z]*[rR][a-zA-Z]*|--recursive)"

DENY = [
    (GIT + r"push\b[^;&|\n]*(\s--force\b|\s--force-with-lease\b|\s-f\b|\s\+\S)",
     "force pushes are not allowed (guardrail)"),
    (r"\bgh\s+repo\s+delete\b", "deleting repositories is not allowed (guardrail)"),
    (r"\brm\s+-[a-zA-Z]*[rR][a-zA-Z]*\s+(?:-[a-zA-Z]+\s+)*(?:/|~)(?=[\s*/]|$)",
     "recursive delete of / or ~ is not allowed (guardrail)"),
    (r"\brm\s+(?:-[a-zA-Z-]+\s+)*" + RM_R + r"\s+(?:-[a-zA-Z-]+\s+)*" + RM_TARGET,
     "recursive delete of ., .., *, ~ or $HOME is not allowed (guardrail)"),
    (CMDPOS + r"sudo(?=\s|$)", "sudo is not allowed (guardrail)"),
    (GIT + r"config\b[^;&|\n]*\s--(?:global|system)\b", "changing global or system git config is not allowed (guardrail)"),
    (CMDPOS + r"diskutil\s+erase", "erasing disks is not allowed (guardrail)"),
    (CMDPOS + r"mkfs(?:\.\w+)?(?=\s|$)", "formatting filesystems is not allowed (guardrail)"),
    (CMDPOS + r"dd\s[^;&|\n]*\bof=/dev/", "writing to devices with dd is not allowed (guardrail)"),
    (r"\b(?:curl|wget)\b[^;&|\n]*\|\s*(?:sudo\s+)?(?:ba|z|da|k)?sh\b", "piping a download into a shell is not allowed (guardrail)"),
    (r"\b(?:ba|z|da|k)?sh\s+<\(\s*(?:curl|wget)\b", "running a download as a script is not allowed (guardrail)"),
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

# Checked against the command with quoted strings removed, so commit message text is not mistaken for flags.
ASK_BARE = [
    (GIT + r"commit\b[^;&|\n]*\s(?:--no-verify\b|--amend\b|(?-i:-[a-zA-Z]*n[a-zA-Z]*)(?=\s|$))",
     "git commit --no-verify/-n/--amend skips hooks or rewrites history; confirm first"),
]
ASK += [
    (r"\bgit\b[^;&|\n]*\s(?:-c\s*|--config-env(?:=|\s+))[\"']?core\.(?:hooksPath|fsmonitor|sshCommand|editor|pager|askPass|gitProxy)\b",
     "setting hook/command-execution git config inline can bypass hooks; confirm first"),
    (GIT + r"config\b[^;&|\n]*\score\.(?:hooksPath|fsmonitor|sshCommand|editor|pager|askPass|gitProxy)\b",
     "changing hook/command-execution git config needs confirmation"),
    (GIT + r"(?:diff|log|show|blame|format-patch)\b[^;&|\n]*\s--output(?![\w-])", "--output writes a file; confirm first"),
    (GIT + r"format-patch\b[^;&|\n]*\s(?:--output-directory|(?-i:-o))(?![\w-])", "format-patch -o writes files; confirm first"),
    (GIT + r"clean\b", "git clean deletes untracked files"),
    (GIT + r"stash\s+(?:drop|clear)\b", "dropping stashes discards work"),
    (CMDPOS + r"swift\s+package\s+(?:resolve|update)\b", "resolving or updating packages fetches code"),
    (CMDPOS + r"xcodebuild\b[^;&|\n]*\s(?:archive|-exportArchive)\b", "archiving/exporting needs confirmation"),
    (CMDPOS + r"(?:brew|npm|pip3?)\s+install\b", "installing packages needs confirmation"),
    (CMDPOS + r"(?:curl|wget)(?=\s|$)", "network downloads need confirmation"),
    (CMDPOS + r"chmod(?=\s|$)", "changing permissions needs confirmation"),
]
bare = re.sub(r"\"(?:[^\"\\]|\\.)*\"|'[^']*'", " ", cmd)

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
for pat, why in ASK_BARE:
    if re.search(pat, bare, F):
        answer("ask", why)
