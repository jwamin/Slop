---
description: Run a UI change through the designer and ux-expert roles in iterative loops, in the retrofuturism house style with a consistent design system and app icon. Use for any change to how an app looks or feels, or when an app lacks a design system or icon.
---
Orchestrate the UI change below. You are the orchestrator. Read the project's `AGENTS.md` first (build/test commands, Shared files, Protected paths, "Design" section) and obey it. House style and rules: `skills/ui/retrofuturism.md` in this plugin. Precedence: the project "Design" section, then the design language (`skills/ui/design-language.md` in this plugin, which refines the house style), then `retrofuturism.md`.

## 1. Plan
Spawn `agentic-kit:architect` with the goal. Ask it to mark each task `ui` or `non-ui`, and for `ui` tasks to list the design tokens file, `DESIGN.md`, components and icon files the task may touch. Treat the design tokens file as a Shared file. Show the plan and **wait for approval**. If the design language is empty (its footer reads `Last reviewed: never`) or absent, tell the user once and offer `/agentic-kit:vision`, but do not block. Tell the designer and ux-expert to read it from the plugin; pass nothing project-specific.

## 2. Branch
One worktree and `task/<name>` branch per task, as in `/agentic-kit:workflow`. UI tasks that share the tokens file or `DESIGN.md` run one after another.

## 3. Design loop (max 3 rounds)
1. Spawn `agentic-kit:designer` in the task's worktree with the task text, file list and test command. It runs its own inspect → change → render → self-critique loop and reports.
2. Spawn `agentic-kit:ux-expert` on the result (give it the designer's screenshots). It returns a verdict and ranked findings.
3. If changes are requested, send the blocker and major findings back to the **same designer** and spawn the UX expert again to re-audit only those. Repeat up to 3 rounds. If blockers remain after round 3, stop and ask the user.
Roles never edit at the same time in one worktree. Only the designer edits; the UX expert is read-only.

## 4. Verify and review
Spawn `agentic-kit:tester`, then `agentic-kit:reviewer`, exactly as in `/agentic-kit:workflow` steps 4 and 5. Failures go back to the designer (or the implementer for non-UI code).

## 5. Hand over
Report per task: branch, commits, rounds used, UX verdict and unresolved minors, checklist result, tests, screenshots, and what was not verified. State whether the app now has a design system and an icon. **Do not merge, push or delete worktrees.**

Escalate to the user for taste decisions that change the palette or icon concept, when a requirement is ambiguous, or when a change would be hard to reverse.

If a section of the project's AGENTS.md is missing, tell the user and have each subagent apply its fallback: missing Protected paths or Shared files are treated as empty and reported (tasks touching the same file are still sequenced), and missing build/test commands mean stop and ask, never guess. A missing Design section means use the design language (`skills/ui/design-language.md`), then `skills/ui/retrofuturism.md`; an empty or absent design language also means use `skills/ui/retrofuturism.md`, and mention it in the hand-over. If there is no AGENTS.md, suggest `/agentic-kit:init`. A legacy `Design language: docs/design-language/VISION.md` line (or a stray VISION.md file) from 0.3.0 is obsolete and ignored: the design language now comes from the plugin, and project-specific deviations belong in the Design section itself. Do not look for that file or report it missing.
