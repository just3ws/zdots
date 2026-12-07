---
id: Z-375
title: '[agent-issue] hister-sync broken by the nogon rename'
status: To Do
assignee: []
created_date: '2026-12-07T19:23:18Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 252895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** medium
**Trace ID:** `45f022781298630621767296642e1b8f`

bin/hister-sync builds its binary path from /opt/homebrew/opt/hister/bin/hister. Homebrew renamed the formula hister to nogon; /opt/homebrew/opt/hister no longer exists (checked 2026-12-07, brew says 'Formula hister was renamed to nogon'), so the tool fails. The old name also appears in Brewfile.home:18, bin/nginx-ctl:33, bin/zdots-endpoints:43, bin/bootstrap:505, etc/system-topology.json:232, docs/platform-map.md:54, docs/local-url-routing.md:37 and tests/docs_contract.bats. Expected: one name, one verb. See docs/research/local-search-index.md.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
