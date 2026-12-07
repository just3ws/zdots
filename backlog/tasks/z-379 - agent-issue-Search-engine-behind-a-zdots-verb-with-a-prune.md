---
id: Z-379
title: '[agent-issue] Search engine behind a zdots verb with a prune'
status: To Do
assignee: []
created_date: '2026-12-07T19:23:30Z'
labels:
  - agent-reported
  - request
dependencies: []
priority: low
ordinal: 256895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** request
**Severity:** low
**Trace ID:** `45f022781298630621767296642e1b8f`

Callers reach the local search engine by its vendor binary path (bin/hister-sync), so an upstream rename breaks them. Request: one zdots verb (e.g. zdots-search) in svc-registry with its port in etc/defaults.env, plus a deletion path that drops index entries whose file is gone (the engine keeps them; its cleanup command doesn't). See docs/research/local-search-index.md.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
