@AGENTS.md

## Claude Code specifics
- Plan mode first for anything touching more than one file or any shared file listed in AGENTS.md.
- Subagents come from the `agentic-kit` plugin (`agentic-kit:architect`, `:implementer`, `:tester`, `:reviewer`); there are no project-level agent files. Spawn them as described in `docs/WORKFLOW.md`; the main session orchestrates and is the only one that writes `docs/PLAN.md`.
- Guardrails are layered: the plugin's Bash hook, `.claude/settings.json` permissions, and `.githooks/`; all enforce the push/merge/force-push/entitlements rules. Do not try to work around a denied command; ask the user.
- Keep README and `docs/PLAN.md` current when behaviour changes.
