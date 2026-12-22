# Issue Tracker: Backlog CLI

Issues for this repo live as markdown files in `backlog/tasks/`, managed by the `backlog` CLI.

## Creating issues

```bash
# Human operator — standard task
backlog task create "Title" --priority medium

# Agent-filed issues (use this when you need operator attention)
zdots-issue "Short description"                        # type defaults to error
zdots-issue --type request  "I need zdots to do Y"
zdots-issue --type friction "Confusing, hard to use, or unclear docs"
zdots-issue --severity high "Blocking my current task"
```

Types: `error` (default), `request`, `friction`. Severity: `critical`, `high`, `medium` (default), `low`.

`zdots-issue` auto-attaches `agent-reported` + type label and the current `ZDOTS_TRACE_ID`.

## Resuming and inspecting filed tickets

`zdots-issue` creates a `Z-NNN` ticket in `backlog/`, records a row in `operational_feedback` (attributed via `--reporter` or `ZDOTS_AGENT_HARNESS`), and prints the exact resume command:

```bash
zdots-ctx recommend          # inspect open feedback and pattern recommendations
backlog task list            # list open tasks
ztask start Z-NNN            # resume the one you want
```

(`zdots-bus` and `zdots-ctx bus-*` were retired in commit `1eca3643`.)

## Fetching a ticket

```bash
backlog task view Z-042
# or read the file directly:
cat backlog/tasks/z-042\ -\ *.md
```

## Updating a ticket

```bash
backlog task edit Z-042 --status "In Progress"
backlog task edit Z-042 --priority high
```

## File structure

```
backlog/tasks/z-NNN - slug.md      ← active tasks
backlog/completed/z-NNN - slug.md  ← completed tasks
backlog/docs/                      ← project documentation
```

Each task file has YAML-like frontmatter with `status`, `priority`, `labels`, and optional `Acceptance Criteria` and `Definition of Done` sections.

## Task IDs

IDs follow the pattern `Z-NNN` (e.g. `Z-092`). Always reference by ID when linking tasks.
