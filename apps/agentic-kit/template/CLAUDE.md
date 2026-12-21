@AGENTS.md

## Claude Code specifics
- Plan mode first for anything touching more than one file or any Shared file listed in AGENTS.md.
- Spawn the `agentic-kit:architect`, `agentic-kit:implementer`, `agentic-kit:tester` and `agentic-kit:reviewer` subagents as described in AGENTS.md; the main session orchestrates and is the only one that writes the plan doc.
- `.claude/settings.json` and the `agentic-kit` hook enforce the push/merge/force-push rules. Do not work around a denied command; ask the user.
