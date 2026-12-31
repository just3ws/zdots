---
id: Z-382
title: '[agent-issue] Full check loses timeout and ctx-mcp tool roster assertions fail'
status: Done
assignee: []
created_date: '2026-12-31T16:53:51Z'
updated_date: '2026-12-31T17:10:59Z'
field_updated_at:
  status: '2026-12-31T17:10:59.556Z'
  content: '2026-12-31T17:10:59.556Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 259895
workflow_history:
  - at: '2026-12-31T16:53:51Z'
    status: To Do
  - at: '2026-12-31T17:06:11Z'
    from: To Do
    status: In Progress
  - at: '2026-12-31T17:10:59Z'
    from: In Progress
    status: Done
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** medium
**Trace ID:** `296133702ec6673b090b711875c228c3`

make check reports exit 127 across MCP suites. On this Mac a new zsh resolves gtimeout only. Running bats directly with the coreutils gnubin directory prepended to PATH across tests/mcp.bats, tests/llama_mcp.bats, tests/docs_contract.bats and tests/phi_boundary.bats leaves two failures in tests/mcp.bats E3 and E4 for the expected count and names. Neither bin/ctx-mcp nor tests/mcp.bats changed since d9983f76. Review PATH and tool inventory separately from Z-381.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->

## Implementation Notes

<!-- SECTION:NOTES:BEGIN -->
Commit 1b2e5bb5 resolves timeout or gtimeout without modifying PATH. Checked exit 124 and both MCP initializers plus Z-249. Updated roster to 13 tools and compared tools/list against call_tool cases. Full make check passed these suites. Remaining 11 failures tracked separately in Z-383 and Z-384.
<!-- SECTION:NOTES:END -->
