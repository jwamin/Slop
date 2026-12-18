"""PreToolUse guard for Bash calls; see guard-bash.sh and docs/GUARDRAILS.md."""
import json, re, shlex, sys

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

# Start of a command: line start or after ; & | ( ` { newline, then optional keywords/wrappers with their
# option tokens (if, while, !, env -i, nice -n 5, timeout -s KILL 10 ...), env assignments, and an optional
# directory part (so /usr/bin/curl counts). Every repeated piece starts with a different character class and
# no piece can cross ; & | ( `, so matching stays linear (spaces and tabs only: a newline is itself an anchor).
_KW = r"(?:if|elif|while|until|then|do|else|time|nohup|exec|command|env|xargs|nice|timeout|!)"
_OPT = r"(?:-[^\s;&|(`]+|\d+[smhd]?|(?-i:[A-Z]+))"
CMDPOS = (r"(?:^|[;&|(`{\n])[ \t]*(?:(?:\w+=[^\s;&|(`]*|" + _KW + r")[ \t]+(?:" + _OPT + r"[ \t]+)*)*"
          r"(?:[^\s;&|(`]*/)?")
# rm targets that wipe the working tree, its parent, the home directory or everything: . .. ./ ./* * ~ ~/ $HOME
RM_TARGET = r"""["']?(?:\.{1,2}/?\*?|\*|~/?\*?|\$\{?HOME\}?/?\*?)["']?(?=\s|[;&|)]|$)"""
RM_R = r"(?:-[a-zA-Z]*[rR][a-zA-Z]*|--recursive)"
_CFG = r"core\.(?:hooksPath|fsmonitor|sshCommand|editor|pager|askPass|gitProxy)\b"

# Matched against the raw command text.
DENY = [
    (GIT + r"push\b[^;&|\n]*(\s--force\b|\s--force-with-lease\b|\s-f\b|\s\+\S)",
     "force pushes are not allowed (guardrail)"),
    (r"\bgh\s+repo\s+delete\b", "deleting repositories is not allowed (guardrail)"),
    # git config --global/--system is denied unless it only reads (--get*, --list, -l, --show-*, get, list)
    (GIT + r"config\b(?![^;&|\n]*\s(?:--get\S*|--list|-l|--show-\S+|--name-only)(?=\s|$))"
           r"(?!\s+(?:--(?:global|system)\s+)?(?:get|list)(?=\s|$))[^;&|\n]*\s--(?:global|system)\b",
     "changing global or system git config is not allowed (guardrail)"),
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
    (r"\bgit\b[^;&|\n]*\s(?:-c\s*|--config-env(?:=|\s+))[\"']?" + _CFG,
     "setting hook/command-execution git config inline can bypass hooks; confirm first"),
    (GIT + r"config\b[^;&|\n]*\s" + _CFG, "changing hook/command-execution git config needs confirmation"),
    (GIT + r"(?:diff|log|show|blame|format-patch)\b[^;&|\n]*\s--output(?![\w-])", "--output writes a file; confirm first"),
    (GIT + r"format-patch\b[^;&|\n]*\s(?:--output-directory|(?-i:-o))(?![\w-])", "format-patch -o writes files; confirm first"),
    (GIT + r"clean\b", "git clean deletes untracked files"),
    (GIT + r"stash\s+(?:drop|clear)\b", "dropping stashes discards work"),
]

# Matched against `bare`: the command with quoted strings and heredoc bodies removed, so words inside
# commit messages and other text are not mistaken for commands.
DENY_BARE = [
    (CMDPOS + r"rm\s+-[a-zA-Z]*[rR][a-zA-Z]*\s+(?:-[a-zA-Z]+\s+)*(?:/|~)(?=[\s*/]|$)",
     "recursive delete of / or ~ is not allowed (guardrail)"),
    (CMDPOS + r"rm\s+(?:-[a-zA-Z-]+\s+)*" + RM_R + r"\s+(?:-[a-zA-Z-]+\s+)*" + RM_TARGET,
     "recursive delete of ., .., *, ~ or $HOME is not allowed (guardrail)"),
    (CMDPOS + r"sudo(?=\s|$)", "sudo is not allowed (guardrail)"),
    (CMDPOS + r"diskutil\s+erase", "erasing disks is not allowed (guardrail)"),
    (CMDPOS + r"mkfs(?:\.\w+)?(?=\s|$)", "formatting filesystems is not allowed (guardrail)"),
    (CMDPOS + r"dd\s[^;&|\n]*\bof=/dev/", "writing to devices with dd is not allowed (guardrail)"),
    (r"\b(?:curl|wget)\b[^;&|\n]*\|\s*(?:sudo\s+)?(?:ba|z|da|k)?sh\b", "piping a download into a shell is not allowed (guardrail)"),
    (r"\b(?:ba|z|da|k)?sh\s+<\(\s*(?:curl|wget)\b", "running a download as a script is not allowed (guardrail)"),
]
ASK_BARE = [
    (CMDPOS + r"swift\s+package\s+(?:resolve|update)\b", "resolving or updating packages fetches code"),
    (CMDPOS + r"xcodebuild\b[^;&|\n]*\s(?:archive|-exportArchive)\b", "archiving/exporting needs confirmation"),
    (CMDPOS + r"xcodebuild\b[^;&|\n]*\s-allowProvisioning", "-allowProvisioning* changes signing on the Apple account"),
    (CMDPOS + r"(?:brew|npm|pip3?)\s+install\b", "installing packages needs confirmation"),
    (CMDPOS + r"(?:curl|wget)(?=\s|$)", "network downloads need confirmation"),
    (CMDPOS + r"chmod(?=\s|$)", "changing permissions needs confirmation"),
    (r"(?<![\w-])GIT_(?:CONFIG_COUNT|CONFIG_KEY_\w+|CONFIG_VALUE_\w+|CONFIG_PARAMETERS|CONFIG_GLOBAL|CONFIG_SYSTEM"
     r"|EXTERNAL_DIFF|SSH_COMMAND|PAGER|EDITOR)=[^\s;&|(`]*(?:[ \t]+\w+=[^\s;&|(`]*)*[ \t]+(?:[^\s;&|(`]*/)?git(?=\s|$)",
     "environment that injects git config or programs needs confirmation"),
]

def strip_heredocs(t):
    lines, out, i, missing = t.split("\n"), [], 0, set()
    while i < len(lines):
        line = lines[i]; out.append(line); i += 1
        for m in re.finditer(r"<<-?[ \t]*(['\"]?)([A-Za-z_]\w*)\1", line):
            tag = m.group(2)
            if tag in missing:
                continue
            for j in range(i, len(lines)):
                if lines[j].strip() == tag:
                    i = j + 1; break
            else:
                missing.add(tag)
            break
    return "\n".join(out)

_SAFE = re.compile(r"[\w$./~*{}@:=+,%-]+\Z")
def _unquote(m):
    s = m.group(0); inner = s[1:-1]
    if _SAFE.match(inner):
        return inner   # a single plain word ("$HOME", "--flag"): the quotes only hide it
    extra = ""
    if s[0] == '"':   # keep command substitutions that live inside double quotes
        extra = " ; ".join(a or b for a, b in re.findall(r"\$\(([^()]*)\)|`([^`]*)`", inner))
    return " ; " + extra + " ; " if extra else " "

bare = re.sub(r"\"(?:[^\"\\]|\\.)*\"|'[^']*'", _unquote, strip_heredocs(cmd))

# --- git commit flags: tokenised, so quoted/abbreviated/combined forms are seen and message text is not ---
_VAL_LONG = ("message", "file", "reuse-message", "reedit-message", "template", "author", "date", "cleanup",
             "trailer", "fixup", "squash", "pathspec-from-file")

def segment(t, i):
    q, j, n = None, i, len(t)
    while j < n:
        c = t[j]
        if q == '"':
            if c == "\\": j += 2; continue
            if c == '"': q = None
        elif q == "'":
            if c == "'": q = None
        else:
            if c == "\\": j += 2; continue
            if c in "\"'": q = c
            elif c in ";&|\n)": break
        j += 1
    return t[i:j]

def risky_commit(seg):
    try:
        toks = shlex.split(seg)
    except ValueError:   # cannot parse: err toward asking
        return re.search(r"(?:^|\s)[\"']?(?:--no-v|--am|-[a-zA-Z]*n)", seg) is not None
    skip = False
    for tok in toks:
        if skip:
            skip = False; continue
        if tok == "--":
            break
        if tok.startswith("--"):
            name = tok[2:]; base = name.split("=")[0]
            if len(base) >= 4 and base.startswith("no-v") and "no-verify".startswith(base): return True
            if len(base) >= 2 and base.startswith("am") and "amend".startswith(base): return True
            if "=" not in name and len(base) >= 3 and any(v.startswith(base) for v in _VAL_LONG): skip = True
        elif re.fullmatch(r"-[A-Za-z]+", tok):
            for k, ch in enumerate(tok[1:]):
                if ch == "n": return True
                if ch in "mFCct": skip = (k == len(tok) - 2); break
                if ch in "uS": break
    return False

def answer(decision, reason):
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": decision,
        "permissionDecisionReason": "agentic-kit: " + reason}}))
    sys.exit(0)

for pat, why in DENY:
    if re.search(pat, cmd, F):
        answer("deny", why)
for pat, why in DENY_BARE:
    if re.search(pat, bare, F):
        answer("deny", why)
for pat, why in ASK:
    if re.search(pat, cmd, F):
        answer("ask", why)
for pat, why in ASK_BARE:
    if re.search(pat, bare, F):
        answer("ask", why)
done = 0   # a later match inside an already-scanned segment is covered by it (keeps this linear)
for m in re.finditer(GIT + r"commit(?![\w-])", cmd, F):
    if m.start() < done:
        continue
    seg = segment(cmd, m.end()); done = m.end() + len(seg)
    if risky_commit(seg):
        answer("ask", "git commit --no-verify/-n/--amend skips hooks or rewrites history; confirm first")
