---
id: Z-384
title: '[agent-issue] GitHub Insights fixture fails percentage calculation'
status: Done
assignee: []
created_date: '2026-12-31T17:10:48Z'
updated_date: '2026-12-31T17:19:22Z'
field_updated_at:
  status: '2026-12-31T17:19:22.159Z'
  content: '2026-12-31T17:19:22.159Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 261895
workflow_history:
  - at: '2026-12-31T17:10:48Z'
    status: To Do
  - at: '2026-12-31T17:19:21Z'
    from: To Do
    status: In Progress
  - at: '2026-12-31T17:19:22Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** medium
**Trace ID:** `296133702ec6673b090b711875c228c3`

make check fails ten tests in tests/zdots_gh_insights.bats. Reproduced with the synthetic acme fixture. The build_dora call at etc/zdots-gh/insights.rb:205 passes a string denominator to pct and line 98 raises TypeError. Expected a rendered report.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
DuckDB JSON emits SUM values as strings. Normalize the denominator before calculating the ratio and preserve n/a for nil or zero. All 11 synthetic Insights tests pass.
<!-- SECTION:NOTES:END -->
