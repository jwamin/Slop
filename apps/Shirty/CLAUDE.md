@AGENTS.md

## Claude Code specifics
- Plan mode first for anything touching more than one file or any shared file listed in AGENTS.md.
- Subagents live in `.claude/agents/` (architect, implementer, tester, reviewer). Spawn them as described in `docs/WORKFLOW.md`; the main session orchestrates and is the only one that writes `docs/PLAN.md`.
- `.claude/settings.json` enforces the push/merge/force-push/entitlements rules. Do not try to work around a denied command; ask the user.
- Keep README and `docs/PLAN.md` current when behaviour changes.
