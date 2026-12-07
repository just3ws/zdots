---
id: Z-377
title: '[agent-issue] Brain full-text indexes sit on encrypted columns'
status: To Do
assignee: []
created_date: '2026-12-07T19:23:29Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 254895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** medium
**Trace ID:** `45f022781298630621767296642e1b8f`

The GIN to_tsvector indexes (db/migrations baseline :22,:36, rebuilt in encrypt_phi_columns :89,:100) index ciphertext, so lib/zdots/models/searchable.rb:9-36 decrypts every row and matches in Ruby. The indexes do nothing and search is a full scan. Expected: index a searchable form or drop the dead indexes. See docs/research/design-lenses-config-coupling.md.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
