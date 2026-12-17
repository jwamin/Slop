# Changelog

## Unreleased
- New roles `designer` and `ux-expert`, each with its own iterative loop, and the `/agentic-kit:ui` skill that runs them (max 3 rounds) before tester and reviewer.
- Retrofuturism house style and the rule "every app has one design system and an icon" (`skills/ui/retrofuturism.md`, new Design section in `template/AGENTS.md`).
- `/agentic-kit:workflow` hands UI tasks to `/agentic-kit:ui`; the architect marks tasks `ui` or `non-ui`.

## 0.1.0
- Plugin: four subagents (architect, implementer, tester, reviewer), `/agentic-kit:workflow` and `/agentic-kit:init` skills, `PreToolUse` Bash guard.
- `agentic-init` for project setup (AGENTS.md, CLAUDE.md, permission rules, git hooks).
- Restructured from the earlier git-submodule version; see docs/ARCHITECTURE.md for why.
