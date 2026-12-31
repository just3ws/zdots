---
id: Z-384
title: '[agent-issue] GitHub Insights fixture fails percentage calculation'
status: To Do
assignee: []
created_date: '2026-12-31T17:10:48Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 261895
workflow_history:
  - at: '2026-12-31T17:10:48Z'
    status: To Do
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
