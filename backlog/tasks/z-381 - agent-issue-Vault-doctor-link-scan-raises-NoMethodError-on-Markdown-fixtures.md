---
id: Z-381
title: '[agent-issue] Vault doctor link scan raises NoMethodError on Markdown fixtures'
status: Done
assignee: []
created_date: '2026-12-31T16:49:24Z'
updated_date: '2026-12-31T17:05:53Z'
field_updated_at:
  status: '2026-12-31T17:05:53.949Z'
  content: '2026-12-31T17:05:53.949Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 258895
workflow_history:
  - at: '2026-12-31T16:49:24Z'
    status: To Do
  - at: '2026-12-31T17:05:33Z'
    from: To Do
    status: In Progress
  - at: '2026-12-31T17:05:53Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** medium
**Trace ID:** `296133702ec6673b090b711875c228c3`

make check fails the scan and acknowledgement fixtures in tests/vault_doctor.bats. Reproduced on d9983f76 with a synthetic Markdown link. libexec/zdots-vault-doctor:215 calls each_value on the Array returned by String#scan. Expected JSON findings and acknowledgement tracking.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Use the destination capture while scanning links. All seven tests in tests/vault_doctor.bats pass, including a label and fragment regression.
<!-- SECTION:NOTES:END -->
