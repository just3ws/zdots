---
id: Z-383
title: '[agent-issue] Diagram drift check reports four stale SVGs'
status: Done
assignee: []
created_date: '2026-12-31T17:10:48Z'
updated_date: '2026-12-31T17:18:35Z'
field_updated_at:
  status: '2026-12-31T17:18:35.097Z'
  content: '2026-12-31T17:18:35.097Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 260895
workflow_history:
  - at: '2026-12-31T17:10:48Z'
    status: To Do
  - at: '2026-12-31T17:18:33Z'
    from: To Do
    status: In Progress
  - at: '2026-12-31T17:18:35Z'
    from: In Progress
    status: Done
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

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Regenerated four SVGs using zdots-diagrams build. Direct D2 output matched byte for byte. Both diagram tests passed.
<!-- SECTION:NOTES:END -->
