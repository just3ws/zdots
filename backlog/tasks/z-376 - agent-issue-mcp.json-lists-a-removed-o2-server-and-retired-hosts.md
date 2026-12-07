---
id: Z-376
title: '[agent-issue] mcp.json lists a removed o2 server and retired hosts'
status: Done
assignee: []
created_date: '2026-12-07T19:23:28Z'
updated_date: '2026-12-07T20:57:10Z'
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Fixed in f8a81433: .mcp.json drops the o2 server and the retired my.localhost and o2.localhost hosts; the rest of the OpenObserve references went in the same commit.
<!-- SECTION:NOTES:END -->
