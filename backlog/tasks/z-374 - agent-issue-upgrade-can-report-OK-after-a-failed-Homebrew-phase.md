---
id: Z-374
title: '[agent-issue] upgrade can report OK after a failed Homebrew phase'
status: To Do
assignee: []
created_date: '2026-11-23T23:44:08Z'
labels:
  - agent-reported
  - error
dependencies: []
priority: medium
ordinal: 251895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** error
**Severity:** medium
**Trace ID:** `53126057080e4fba427b4b6b7b5e1490`

During the authorized 2026-11-23 safe upgrade, brew update --verbose failed to download the platform package manifest and run_cmd returned status 1, but upgrade-homebrew continued to later phases. The module is called in an if condition by upgrade, which suppresses errexit. A later successful command can mask the earlier failure in the final summary. The Homebrew module also defines run_cmd dynamically, and later modules are logged as upgrade-homebrew. Evidence: /private/tmp/zdots-upgrade-2026-11-23.log and the machine-local upgrade-homebrew log for run 20261123T173739-80453. Report only; no shared infrastructure patch attempted.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
