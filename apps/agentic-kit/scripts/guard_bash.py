"""PreToolUse guard for Bash calls; see guard-bash.sh and docs/GUARDRAILS.md.

Best effort, text based. Design rules:
- A bug in the quote/heredoc stripper may cost a prompt but must never cause a silent pass, so every rule that
  depends on the stripped text has a raw-text fallback that asks.
- Safety must not depend on regex luck: the whole analysis runs under a time budget (SIGALRM, default 3 s,
  well below the 10 s hook timeout) and answers `ask` when it is exceeded.
"""
import bisect, json, os, re, shlex, sys

F = re.I
MAX_CMD = 150000     # longer commands are not analysed: ask
BIG_CMD = 20000      # longer commands skip the stripping tiers: raw-text deny rules plus ask only

# A git global-option value is a run of word pieces: double-quoted, single-quoted, backslash-escaped or bare.
_V = r"""(?:"(?:[^"\\]|\\.)*"|'[^']*'|\\.|[^\s"'\\])+"""
_VALNAMES = r"(?:git-dir|work-tree|namespace|attr-source|config-env|super-prefix)"
# one global option; must be followed by whitespace. The generic --long-opt branch excludes the value-taking names
# so the branches never overlap.
_GITOPT = re.compile(
    r"(?:-[Cc]\s+" + _V
    + r"|--" + _VALNAMES + r"(?:=|\s+)" + _V
    + r"|--(?!" + _VALNAMES + r"(?![\w-]))[a-z][a-z-]*(?:=" + _V + r")?"
    + r"|-p)(?=\s)", F)
_WS = re.compile(r"\s+")
_GITWORD = re.compile(r"(?<![\w-])git(?=\s)", F)

def git_calls(text):
    """Yield (start of `git`, start of its subcommand) for every `git` word, with any number of global options
    skipped by a deterministic scan. Chain ends are memoised, so the whole scan is linear in len(text)."""
    memo = {}
    for m in _GITWORD.finditer(text):
        pos = _WS.match(text, m.end()).end()
        path = []
        while True:
            if pos in memo:
                end = memo[pos]; break
            o = _GITOPT.match(text, pos)
            if not o:
                end = pos; break
            path.append(pos)
            pos = _WS.match(text, o.end()).end()
        for q in path:
            memo[q] = end
        yield m.start(), end

# Start of a command: line start or after ; & | ( ) { ` newline, then optional keywords/wrappers with their
# option tokens (if, while, !, env -i, nice -n 5, timeout -s KILL 10 ...), env assignments, a leading
# backslash, and an optional directory part (so /usr/bin/curl counts). Keywords are lowercase only, options never
# start like a keyword or assignment, and nothing repeated can cross ; & | ( ) { } or a backtick, so the
# repeated pieces are disjoint and matching stays linear (the test suite fuzzes this).
_C = r"[^\s;&|(){}`]"
_KW = r"(?-i:if|elif|while|until|then|do|else|time|nohup|exec|command|env|xargs|nice|timeout|stdbuf|caffeinate|!)"
_OPT = r"(?:-" + _C + r"+|\d+[smhd]?|(?-i:[A-Z]+))"
CMDPOS = (r"(?:^|[;&|(){`\n])[ \t]*\\?(?:(?:\w+=" + _C + r"*|" + _KW + r")[ \t]+(?:" + _OPT + r"[ \t]+)*)*"
          r"(?:" + _C + r"*/)?")
W = r"(?<![\w-])"
SEP = re.compile(r"[;&|\n]")
_CFG = r"core\.(?:hooksPath|fsmonitor|sshCommand|editor|pager|askPass|gitProxy)\b"
RAWNOTE = " (the text appears inside quotes or a substitution; confirm)"

# ---------------------------------------------------------------- text helpers
_SAFE = re.compile(r"[\w$./~*{}@:=+,%-]+\Z")
_HD = re.compile(r"(?<!<)<<(?!<)-?[ \t]*(['\"]?)([A-Za-z_]\w*)\1")
_IDENT = re.compile(r"[A-Za-z_]\w*\Z")

def _first_heredoc(line):
    """First `<<TAG` on the line that is a real heredoc: not `<<<`, not after `$((`, not inside quotes (a `$(` or
    backtick opened inside double quotes counts as outside: `-m "$(cat <<'EOF'`). One pass over the line."""
    ms = list(_HD.finditer(line))
    if not ms:
        return None
    arith = line.find("$((")
    q, sub, i = None, 0, 0
    for m in ms:
        upto = m.start()
        while i < upto:
            c = line[i]
            if q is None:
                if c == "\\": i += 1
                elif c in "\"'": q = c; sub = 0
            elif q == "'":
                if c == "'": q = None
            else:
                if c == "\\": i += 1
                elif c == "$" and line[i + 1:i + 2] == "(": sub += 1; i += 1
                elif c == "`": sub = 0 if sub else 1
                elif c == ")" and sub: sub -= 1
                elif c == '"' and not sub: q = None
            i += 1
        if 0 <= arith < upto or q == "'" or (q == '"' and not sub):
            continue
        return m
    return None

def strip_heredocs(t):
    if "<<" not in t:
        return t
    lines = t.split("\n"); idx = {}
    for k, l in enumerate(lines):
        s = l.strip()
        if s and _IDENT.match(s):
            idx.setdefault(s, []).append(k)
    out, i = [], 0
    while i < len(lines):
        line = lines[i]; out.append(line); i += 1
        m = _first_heredoc(line) if "<<" in line else None
        if m:
            lst = idx.get(m.group(2))
            if lst:
                p = bisect.bisect_left(lst, i)
                if p < len(lst):
                    i = lst[p] + 1
    return "\n".join(out)

def _plain(inner):
    return inner if _SAFE.match(inner) else " "

def strip(t):
    """Command text without heredoc bodies, comments and quoted strings (single plain words stay). Double-quoted
    strings holding `$(` or a backtick are kept whole. Unterminated quotes are kept verbatim."""
    t = strip_heredocs(t)
    out, i, n = [], 0, len(t)
    while i < n:
        c = t[i]
        if c == "\\":
            nx = t[i + 1:i + 2]
            out.append(" " if nx == "\n" else "_" if nx in ("'", '"') else t[i:i + 2]); i += 2
        elif c == "#" and (i == 0 or t[i - 1] in " \t\n;&|("):
            j = t.find("\n", i); i = n if j < 0 else j
        elif c == "$" and t[i + 1:i + 2] == "'":
            j = i + 2
            while j < n and t[j] != "'":
                j += 2 if t[j] == "\\" else 1
            if j >= n:
                out.append(t[i:]); break
            out.append(_plain(t[i + 2:j])); i = j + 1
        elif c == "'":
            j = t.find("'", i + 1)
            if j < 0:
                out.append(t[i:]); break
            out.append(_plain(t[i + 1:j])); i = j + 1
        elif c == '"':
            j = i + 1
            while j < n and t[j] != '"':
                j += 2 if t[j] == "\\" else 1
            if j >= n:
                out.append(t[i:]); break
            inner = t[i + 1:j]
            out.append(t[i:j + 1] if ("$(" in inner or "`" in inner) else _plain(inner)); i = j + 1
        else:
            out.append(c); i += 1
    return "".join(out)

def segment(t, i):
    """Text of the simple command that starts at i: up to an unquoted ; | newline backtick, a lone &, or a ) that
    closes a ( opened before. Redirections (2>&1, &>f, >&) are not separators."""
    q, depth, j, n = None, 0, i, len(t)
    while j < n:
        c = t[j]
        if q == '"':
            if c == "\\": j += 2; continue
            if c == '"': q = None
        elif q == "'":
            if c == "'": q = None
        elif q == "A":   # $'...'
            if c == "\\": j += 2; continue
            if c == "'": q = None
        else:
            if c == "\\": j += 2; continue
            if c in "\"'": q = c
            elif c == "$" and t[j + 1:j + 2] == "'": q = "A"; j += 1
            elif c == "(": depth += 1
            elif c == ")":
                if depth == 0: break
                depth -= 1
            elif c in ";\n`": break
            elif c == "|":
                if not (j > i and t[j - 1] == ">"): break
            elif c == "&":
                if not ((j > i and t[j - 1] in "<>") or t[j + 1:j + 2] == ">"): break
        j += 1
    return t[i:j]

def tokens(seg):
    try:
        return shlex.split(seg)
    except ValueError:   # unparsable: split on whitespace and drop quote characters
        return [w.strip("\"'`);") for w in seg.split()]

# ---------------------------------------------------------------- tokenised checks
_PUSH_VAL = ("repo", "receive-pack", "exec", "push-option")
def push_force(tail):
    skip = False
    for t in tokens(tail):
        if skip:
            skip = False; continue
        if t.startswith("--"):
            base = t[2:].split("=")[0]
            if base.startswith("force-") or (len(base) >= 3 and "force".startswith(base)):
                return True
            if "=" not in t and len(base) >= 3 and any(v.startswith(base) for v in _PUSH_VAL): skip = True
        elif re.fullmatch(r"-[A-Za-z]+", t):
            for k, ch in enumerate(t[1:]):
                if ch == "f": return True
                if ch == "o": skip = (k == len(t) - 2); break
        elif t.startswith("+") and len(t) > 1:
            return True
    return False

_READ = {"--get", "--get-all", "--get-regexp", "--get-urlmatch", "--list", "-l", "get", "list"}
def config_write_global(tail):
    toks = tokens(tail)
    if not any(t in ("--global", "--system") for t in toks):
        return False
    for t in toks:   # a read action must come before the first positional (key or subcommand)
        if t in _READ:
            return False
        if not t.startswith("-"):
            break
    return True

_VAL_LONG = ("message", "file", "reuse-message", "reedit-message", "template", "author", "date", "cleanup",
             "trailer", "fixup", "squash", "pathspec-from-file")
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
_NET = re.compile(r"(?:^|\s)(?:--no-v(?:e(?:r(?:i(?:f(?:y)?)?)?)?)?|--am(?:e(?:n(?:d)?)?)?)(?=[\s;&|)]|$)", F)

_DANGER = {"/", "/*", "~", "~/", "~/*", "$HOME", "$HOME/", "$HOME/*", "${HOME}", "${HOME}/", "${HOME}/*",
           ".", "..", "./", "../", "./*", "../*", ".*", "*"}
def rm_danger(seg):
    rec = bad = opts_done = False
    for t in tokens(seg):
        if not opts_done and t == "--":
            opts_done = True
        elif not opts_done and t.startswith("-"):
            if t == "--recursive" or re.fullmatch(r"-[A-Za-z]*[rR][A-Za-z]*", t):
                rec = True
        elif t in _DANGER:
            bad = True
    return rec and bad
def dd_device(seg): return any(t.startswith("of=/dev/") for t in tokens(seg))
def xcodebuild_risky(seg):
    return any(t in ("archive", "-exportArchive") or t.startswith("-allowProvisioning") for t in tokens(seg))

def _attribution(text):
    seen = 0
    for m in re.finditer(r"co-authored-by\s*[:=]", text, F):   # one line is checked once: linear
        if m.start() < seen:
            continue
        e = text.find("\n", m.end()); e = len(text) if e < 0 else e; seen = e
        if re.search(r"claude|anthropic", text[m.end():e], F):
            return True
    return re.search(r"claude-session\s*[:=]|generated with \[?claude", text, F) is not None

# ---------------------------------------------------------------- the analysis
def analyse(cmd, test_stall=None):
    """Return (denies, asks): lists of reasons."""
    denies, asks = [], []
    def deny(why): denies.append(why)
    def ask(why): asks.append(why)
    if test_stall:   # tests only: stand in for a slow analysis so the time budget can be exercised
        import time
        time.sleep(test_stall)
    big = len(cmd) > BIG_CMD
    calls = list(git_calls(cmd))

    def for_each_sub(sub, fn, by="piece"):
        """fn(tail) for each `git [opts] <sub>`; tail is the rest of the piece (to ; & | newline) or the segment.
        A call inside an already-scanned tail is skipped, which keeps this linear."""
        rx = re.compile(sub, F); done = 0
        for gs, ss in calls:
            if gs < done:
                continue
            m = rx.match(cmd, ss)
            if not m:
                continue
            if by == "piece":
                e = SEP.search(cmd, m.end()); end = e.start() if e else len(cmd)
            else:
                end = m.end() + len(segment(cmd, m.end()))
            done = end
            if fn(cmd[m.end():end]):
                return True
        return False

    # ---- raw-text deny rules (as on main)
    if for_each_sub(r"push\b", lambda tail: re.search(r"(\s--force\b|\s--force-with-lease\b|\s-f\b|\s\+\S)", tail, F)):
        deny("force pushes are not allowed (guardrail)")
    if re.search(r"\bgh\s+repo\s+delete\b", cmd, F):
        deny("deleting repositories is not allowed (guardrail)")
    # `rm` that is the subcommand of a git call on the same line (`git -C x rm ...`) is `git rm`, not rm
    git_rm = {ss for gs, ss in calls if cmd.startswith("rm", ss) and cmd.find("\n", gs, ss) < 0}
    # main's rule for / and ~
    for m in re.finditer(r"(?<![\w-])rm\s+-[a-zA-Z]*[rR][a-zA-Z]*\s+(?:-[a-zA-Z]+\s+)*(?:/|~)(?=[\s*/]|$)", cmd, F):
        if m.start() not in git_rm:
            deny("recursive delete of / or ~ is not allowed (guardrail)")
            break
    for gs, ss in calls:   # first `git commit`: attribution anywhere after it
        m = re.compile(r"commit\b", F).match(cmd, ss)
        if m:
            if _attribution(cmd[m.end():]):
                deny("commit messages must not carry Claude attribution (guardrail)")
            break
    m = re.search(r"\bgh\s+pr\s+(?:create|edit)\b", cmd, F)
    if m and re.search(r"generated with \[?claude", cmd[m.end():], F):
        deny("PR descriptions must not carry Claude attribution (guardrail)")

    # ---- git push / config, tokenised
    if for_each_sub(r"push(?![\w-])", push_force, by="segment"):
        deny("force pushes are not allowed (guardrail)")
    if for_each_sub(r"config(?![\w-])", config_write_global, by="segment"):
        deny("changing global or system git config is not allowed (guardrail)")

    # ---- command-position rules, two tiers
    # tier 1: CMDPOS matches on the stripped text -> the rule's decision; tier 2: the same word appears anywhere in
    # the raw text -> ask only, so a payload hidden by any stripper limitation still prompts. Above BIG_CMD the
    # stripped text is not built at all and only tier 2 runs.
    bare = None if big else strip(cmd)

    def two_tier(kind, body, why):
        if bare is not None and re.search(CMDPOS + body, bare, F):
            (deny if kind == "deny" else ask)(why)
        elif re.search(W + body, cmd, F):
            ask(why + RAWNOTE)

    for kind, body, why in [
        ("deny", r"sudo(?![\w-])", "sudo is not allowed (guardrail)"),
        ("deny", r"diskutil\s+erase", "erasing disks is not allowed (guardrail)"),
        ("deny", r"mkfs(?:\.\w+)?(?![\w-])", "formatting filesystems is not allowed (guardrail)"),
        ("ask", r"swift\s+package\s+(?:resolve|update)\b", "resolving or updating packages fetches code"),
        ("ask", r"(?:brew|npm|pip3?)\s+install\b", "installing packages needs confirmation"),
        ("ask", r"(?:curl|wget)(?![\w-])", "network downloads need confirmation"),
        ("ask", r"chmod(?![\w-])", "changing permissions needs confirmation"),
    ]:
        two_tier(kind, body, why)

    def pipe_to_shell(text):
        done = 0
        for m in re.finditer(r"\b(?:curl|wget)\b", text, F):
            if m.start() < done:
                continue
            e = SEP.search(text, m.end()); end = e.start() if e else len(text); done = end
            if e and text[end] == "|" and re.match(r"\|\s*(?:sudo\s+)?(?:ba|z|da|k)?sh\b", text[end:], F):
                return True
        return False
    shell_from_net = r"\b(?:ba|z|da|k)?sh\s+<\(\s*(?:curl|wget)\b"
    if bare is not None and (pipe_to_shell(bare) or re.search(shell_from_net, bare, F)):
        deny("piping a download into a shell is not allowed (guardrail)")
    elif pipe_to_shell(cmd) or re.search(shell_from_net, cmd, F):
        ask("piping a download into a shell is not allowed" + RAWNOTE)

    def word_rule(kind, word, check, why, exempt_git=False):
        def run(text, pat, skip):
            done = 0
            for m in re.finditer(pat, text, F):
                if m.start() < done or m.start() in skip:
                    continue
                seg = segment(text, m.end()); done = m.end() + len(seg)
                if check(seg):
                    return True
            return False
        skip = git_rm if exempt_git else ()
        if bare is not None and run(bare, CMDPOS + word + r"(?=\s)", ()):
            (deny if kind == "deny" else ask)(why)
        elif run(cmd, W + word + r"(?=\s)", skip):
            ask(why + RAWNOTE)
    word_rule("deny", "rm", rm_danger, "recursive delete of ., .., *, ~, / or $HOME is not allowed (guardrail)", exempt_git=True)
    word_rule("deny", "dd", dd_device, "writing to devices with dd is not allowed (guardrail)")
    word_rule("ask", "xcodebuild", xcodebuild_risky, "archive/export/-allowProvisioning* need confirmation")

    # ---- raw-text ask rules
    def sub_ask(sub, tails, why):
        if for_each_sub(sub, lambda tail: all(re.search(t, tail, F) for t in tails)):
            ask(why)
    sub_ask(r"(?:push|merge|rebase)\b", [], "pushing, merging and rebasing need the user's explicit say-so")
    sub_ask(r"reset\s+--hard\b", [], "git reset --hard discards work")
    sub_ask(r"branch\b", [r"\s(?-i:-[a-zA-Z]*D[a-zA-Z]*)(?=\s|$)"], "force-deleting a branch needs confirmation")
    sub_ask(r"branch\b", [r"\s(?-i:--del\w*|-[a-z]*d[a-z]*)(?=\s|$)", r"\s(?-i:--forc\w*|-[a-z]*f[a-z]*)(?=\s|$)"],
            "force-deleting a branch needs confirmation")
    sub_ask(r"tag\s+(?-i:-d)\b", [], "deleting a tag needs confirmation")
    sub_ask(r"worktree\s+remove\b", [], "removing a worktree needs confirmation")
    sub_ask(r"clean\b", [], "git clean deletes untracked files")
    sub_ask(r"stash\s+(?:drop|clear)\b", [], "dropping stashes discards work")
    sub_ask(r"config\b", [r"\s" + _CFG], "changing hook/command-execution git config needs confirmation")
    sub_ask(r"(?:diff|log|show|blame|format-patch)\b", [r"\s--output(?![\w-])"], "--output writes a file; confirm first")
    sub_ask(r"format-patch\b", [r"\s(?:--output-directory|(?-i:-o))(?![\w-])"], "format-patch -o writes files; confirm first")
    # inline `git -c core.hooksPath=...` / --config-env anywhere after the word git
    done = 0
    for m in _GITWORD.finditer(cmd):
        if m.start() < done:
            continue
        e = SEP.search(cmd, m.end()); end = e.start() if e else len(cmd); done = end
        if re.search(r"(?:^|\s)(?:-c\s*|--config-env(?:=|\s+))[\"']?" + _CFG, cmd[m.end():end], F):
            ask("setting hook/command-execution git config inline can bypass hooks; confirm first")
            break
    if re.search(r"(?<![\w-])GIT_(?:CONFIG_COUNT|CONFIG_KEY_\w+|CONFIG_VALUE_\w+|CONFIG_PARAMETERS|CONFIG_GLOBAL|CONFIG_SYSTEM"
                 r"|EXTERNAL_DIFF|SSH_COMMAND|PAGER|EDITOR)=", cmd):
        ask("environment that injects git config or programs needs confirmation")

    # ---- git commit flags, tokenised; the safety net looks for a --no-v…/--am… word anywhere (once)
    done, seen_commit = 0, False
    for gs, ss in calls:
        m = re.compile(r"commit(?![\w-])", F).match(cmd, ss)
        if not m:
            continue
        seen_commit = True
        if gs < done:
            continue
        seg = segment(cmd, m.end()); done = m.end() + len(seg)
        if risky_commit(seg):
            ask("git commit --no-verify/-n/--amend skips hooks or rewrites history; confirm first")
            break
    else:
        if seen_commit and _NET.search(bare if bare is not None else cmd):
            ask("git commit --no-verify/-n/--amend skips hooks or rewrites history; confirm first")
    return denies, asks

# ---------------------------------------------------------------- time budget and entry point
class _Budget(Exception):
    pass

def run(cmd, budget=3.0, test_stall=None):
    """Return ("deny"|"ask", reason) or None. Never raises: an internal error, a command that is too long and a
    blown time budget all answer ask."""
    if len(cmd) > MAX_CMD:
        return "ask", "the command is too long for the guard to analyse; confirm first"
    armed = False
    try:
        import signal
        def on_alarm(signum, frame):
            raise _Budget()
        signal.signal(signal.SIGALRM, on_alarm)
        signal.setitimer(signal.ITIMER_REAL, budget)
        armed = True
    except (ImportError, AttributeError, ValueError, OSError):
        pass   # no SIGALRM here (for example Windows): the length cap and the hook timeout are all that remain
    try:
        denies, asks = analyse(cmd, test_stall)
    except _Budget:
        return "ask", "guard analysis timed out; confirm first"
    except Exception:
        return "ask", "the guard could not analyse this command; confirm first"
    finally:
        if armed:
            try:
                signal.setitimer(signal.ITIMER_REAL, 0)
            except Exception:
                pass
    if denies:
        return "deny", denies[0]
    if asks:
        return "ask", asks[0]
    return None

def main():
    try:
        data = json.load(sys.stdin)
        ti = data.get("tool_input") if isinstance(data, dict) else None
        cmd = ti.get("command") if isinstance(ti, dict) else None
    except Exception:
        return
    if not isinstance(cmd, str) or not cmd:
        return
    try:   # test hooks: shorten the budget, or stall so the deadline is certain to fire
        budget = min(max(float(os.environ.get("AGENTIC_GUARD_BUDGET", "3")), 0.001), 5.0)
        stall = float(os.environ.get("AGENTIC_GUARD_TEST_STALL", "0")) or None
    except ValueError:
        budget, stall = 3.0, None
    res = run(cmd, budget, stall)
    if res:
        print(json.dumps({"hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": res[0],
            "permissionDecisionReason": "agentic-kit: " + res[1]}}))

if __name__ == "__main__":
    main()
