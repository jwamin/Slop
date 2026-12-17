@AGENTS.md
@__KIT__/AGENTS.base.md

## Claude Code specifics
- Plan mode first for anything touching more than one file or any Shared file.
- Subagents live in `.claude/agents/` (architect, implementer, tester, reviewer); the main session orchestrates and is the only one that writes the plan doc.
- `.claude/settings.json` enforces the push/merge/force-push rules. Do not work around a denied command; ask the user.
