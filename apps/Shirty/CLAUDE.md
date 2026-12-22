@AGENTS.md

## Claude Code specifics
- Multi-task or shared-file work follows the `/agentic-kit:workflow` skill (long form in `docs/WORKFLOW.md`), which says when to plan first and when to use the plugin's subagents; there are no project-level agent files. Small or single-area changes are done directly. The plan doc is `docs/PLAN.md`.
- Guardrails are layered: the plugin's Bash hook, `.claude/settings.json` permissions, and `.githooks/`; all enforce the push/merge/force-push/entitlements rules. Do not try to work around a denied command; ask the user.
- Keep README and `docs/PLAN.md` current when behaviour changes.
