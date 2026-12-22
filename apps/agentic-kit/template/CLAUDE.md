@AGENTS.md

## Claude Code specifics
- Multi-task or Shared-file work follows the `/agentic-kit:workflow` skill, which says when to plan first and when to use the plugin's subagents. Small or single-area changes are done directly.
- `.claude/settings.json` and the `agentic-kit` hook enforce the push/merge/force-push rules. Do not work around a denied command; ask the user.
