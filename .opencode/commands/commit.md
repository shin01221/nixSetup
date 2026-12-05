---
description: Stage all changes and split them into focused, well-messaged commits
---

Stage all changes in this repository and split them into logical commits.

## Steps

1. Run `git add -A` so new files are staged too (flakes only see the git tree).
2. Inspect `git status --short`, `git diff --cached --stat`, and the full staged
   diff before committing.
3. Never stage or commit secrets: skip anything under `secrets/`, decrypted
   agenix values, tokens, or files matched by `.gitignore`.
4. Group the staged changes into the smallest sensible set of commits, one
   concern per commit. Common splits:
   - flake input + feature module + host feature-list wiring
   - documentation (`AGENTS.md`, `.opencode/operator-notes.md`)
   - agent tooling (`.opencode/commands/`, `.opencode/skills/`)
5. Commit each group with a Conventional Commits subject (`feat:`, `fix:`,
   `docs:`, `refactor:`, `chore:`) and an optional scope, for example
   `feat(nix-agent): add the MCP server and passwordless activation`.
   Keep subjects imperative and under ~72 characters. Add a short body only
   when the reason for the change is non-obvious.
6. Stage each group explicitly with `git add -- <paths>` so unrelated changes
   stay unstaged. Commit with `git commit`; do not use `git commit -a`.
7. Do not push, amend, rebase, tag, or rewrite history unless asked.

## Report

Show `git log --oneline` for the new commits and `git status --short` for
anything left unstaged. If a change does not fit any group, leave it unstaged
and say why.
