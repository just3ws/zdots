---
id: Z-378
title: '[agent-issue] One inventory check for what runs'
status: To Do
assignee: []
created_date: '2026-12-07T19:23:30Z'
labels:
  - agent-reported
  - request
dependencies: []
priority: medium
ordinal: 255895
---

## Description

<!-- SECTION:DESCRIPTION:BEGIN -->
**Type:** request
**Severity:** medium
**Trace ID:** `45f022781298630621767296642e1b8f`

Platform Services, LaunchAgents, MCP servers and ports are listed in several places (lib/svc-registry.bash, etc/defaults.env, .mcp.json, etc/system-topology.json) and have drifted: hister runs as a Homebrew service outside svc-registry so zsvc health and zdots-doctor can't see it; platform-service-plane.md still shows OpenObserve. Request: zdots-doctor fails on anything running that isn't registered and anything registered that's gone (NIST SP 800-53 CM-8). See docs/research/design-lenses-config-coupling.md.

---
*Filed via `zdots-issue`. Operator review required before any changes are made.*
*Do not modify zdots to work around this issue — wait for operator resolution.*
<!-- SECTION:DESCRIPTION:END -->
