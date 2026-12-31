---
id: Z-383
title: '[agent-issue] Diagram drift check reports four stale SVGs'
status: To Do
assignee: []
created_date: '2026-12-31T17:10:48Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 260895
workflow_history:
  - at: '2026-12-31T17:10:48Z'
    status: To Do
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** medium
**Trace ID:** `296133702ec6673b090b711875c228c3`

During make check, bin/zdots-diagrams check with D2 v0.12.1 reports stale local-ai-and-knowledge-layer, local-url-routing, platform-ecosystem and service-plane-and-observability SVGs. Review generated differences before refreshing.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
