---
id: Z-373
title: Curate the scanned zdots architecture
status: To Do
assignee: []
created_date: '2026-11-23T23:43:05Z'
labels: []
dependencies: []
references:
  - docs/platform-map.md
  - docs/constitution.md
  - groma/config.json
  - groma/project.md
type: docs
ordinal: 250895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
The current Groma map is an uncurated first scan with unexplained elements and no actors, external systems, or workflows. The operator explicitly requested architecture curation after completing the downstream refresh and software upgrade. Make the map useful to a developer new to the platform, grounded in current code and documented ownership, while clearly identifying languages and subsystems outside scanner coverage.
<!-- SECTION:DESCRIPTION:END -->

## Acceptance Criteria
<!-- AC:BEGIN -->
- [ ] #1 Every visible architecture element explains its current responsibility and supported source ownership
- [ ] #2 Actors, external systems, and representative flows describe verified interactions
- [ ] #3 Retired, experimental, and development-only elements do not appear as current product architecture
- [ ] #4 Scanner coverage gaps and uncertain boundaries are explicit
- [ ] #5 Two consecutive scans preserve curated ownership and meaning, and the exported browser map has been reviewed
<!-- AC:END -->

## Definition of Done
<!-- DOD:BEGIN -->
- [ ] #1 All acceptance criteria checked with evidence (command output, file path, or test result)
- [ ] #2 make check passes with output captured in task notes or commit message
- [ ] #3 All related changes committed — git status clean for files touched by this task
<!-- DOD:END -->
