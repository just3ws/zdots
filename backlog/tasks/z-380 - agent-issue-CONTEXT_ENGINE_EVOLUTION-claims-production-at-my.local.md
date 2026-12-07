---
id: Z-380
title: '[agent-issue] CONTEXT_ENGINE_EVOLUTION claims production at my.local'
status: To Do
assignee: []
created_date: '2026-12-07T19:23:31Z'
labels:
  - agent-reported
  - friction
dependencies: []
priority: low
ordinal: 257895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** friction
**Severity:** low
**Trace ID:** `45f022781298630621767296642e1b8f`

docs/CONTEXT_ENGINE_EVOLUTION.md:5-14 says the context engine is in production at my.local, but docs/local-url-routing.md:70 and ADR-0004 retire my.local and its LaunchAgent isn't installed. Expected: the doc states its real status.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
