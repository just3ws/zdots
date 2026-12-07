# CLAUDE.md — zdots

All repository policy, operating discipline, and architecture conventions live in AGENTS.md. Claude Code loads it through this import (a plain link isn't read):

@AGENTS.md

Skills live in `.agents/skills/`; `.claude/skills/` links to them so Claude Code sees the same set (`zdots-skills-sync`).

## Sole Authorship & No AI Attribution

- **Sole Author:** **Mike Hall `<mike@just3ws.com>` (`just3ws`)** is the sole author of this repository.
- **No AI Attribution, Anywhere:** Never add `Co-Authored-By:` trailers naming Claude, Anthropic, or any AI tool/model, "Generated with …" lines, 🤖 badges, `Claude-Session:` / session links, or "written by AI" notes in commits, PRs, code, comments, docs, or tickets. Enforced by `.githooks/commit-msg`.
- **Signed Commits:** All commits are signed via 1Password SSH (`mike@just3ws.com`). Never pass `--no-gpg-sign`.
