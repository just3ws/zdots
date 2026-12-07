---
id: Z-376
title: '[agent-issue] mcp.json lists a removed o2 server and retired hosts'
status: To Do
assignee: []
created_date: '2026-12-07T19:23:28Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: low
ordinal: 253895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** low
**Trace ID:** `45f022781298630621767296642e1b8f`

.mcp.json registers an o2 MCP server whose bin/o2-mcp no longer exists (OpenObserve is retired), and the playwright allowlist still names the retired my.localhost and o2.localhost. Expected: the MCP inventory matches what exists. See docs/research/design-lenses-config-coupling.md (CM-8).

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
