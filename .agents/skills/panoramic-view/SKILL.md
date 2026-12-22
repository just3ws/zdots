---
name: panoramic-view
description: Inspect, compare, and calibrate durable Panoramic workflow evidence without starting processing workers or mixing control runs into operational measurements.
---

# Panoramic View

Panoramic View is permanent process instrumentation. The synthetic tracer is
its control test, not a separate measurement path. Ordinary eligible runs emit
the same versioned evidence envelope.

This skill is the one source for Panoramic View. AGENTS.md only points here.

## Check It Can Run Here

Panoramic evidence lives in media-pipeline and Context Engine. Before anything
else, resolve the CLI. Prefer an installed `mp`; when the current directory is
a media-pipeline checkout and the global command is absent, use the repository
wrapper:

```zsh
if command -v mp >/dev/null 2>&1; then
  MP=mp
elif [ -x bin/mp ]; then
  MP=bin/mp
else
  MP=
fi
```

If `MP` is empty, say so in one line and stop. Don't install media-pipeline,
start Context Engine, or reach for another data source to stand in for it. A
machine without the installed CLI or repository wrapper (a work profile, a fresh
install) has no Panoramic evidence to read. Use `"$MP"` for the read-only CLI
examples below.

## Read workflow evidence

- `"$MP" panoramic runs [limit]` lists run, journey, workflow, contract, and run class.
- `"$MP" panoramic journey <journey-uuid>` walks a journey's executions and ordered checkpoint evidence.
- `"$MP" panoramic compare <baseline-run-uuid> <candidate-run-uuid>` compares aligned checkpoint IDs.
- `"$MP" panoramic calibrate <workflow-id> [--flow <flow-id>] [--class operational|control] [--since ISO8601]` reports sample counts, distributions, and route reasons. Operational is the default cohort.
- `"$MP" panoramic evaluate-slos` stores the configured policy-window evaluation. The default policy file has no objectives and raises no Alerts.
- `/panoramic`, `/panoramic/compare`, and `/panoramic/orbit` (4D Orbit & Journey Sequencer, `?mode=tron` for Tron Grid Flythrough) render the same run, comparison, and calibration services.
- `zdots grid` (`status`, `ride`/`tron`, `open`, `docs`, `record`) provides the read-only `zdots` control-plane CLI for epistemic node health, gate pass-throughs, Tron flythrough launch, and 1080p capture without starting background workers.

These inspection commands do not enqueue or start work. Do not invoke a worker
status command unless its implementation is confirmed read-only. In this
environment, `zdots-ctx worker status` starts a worker.

## Interpret identifiers and outcomes

- `journey_id` is the stable work-item lifecycle identity.
- `run_id` is one execution; completed work processed again gets another run.
- `correlation_id` follows asynchronous jobs and downstream replies. It is not
  the OTel `trace_id`.
- `flow_id` is an immutable workflow contract version; `workflow_id` groups
  comparable versions.
- A gate's eligible/continued/offramp counts are recorded on its decision
  result, never its entry marker. Holds and deferred work are explicit outcomes.
- Each marker carries safe run-entry context, its preceding checkpoint, and the
  ordered prior gate decisions. Gateway markers use the stable flow-node
  `gate_id`; entry, exit, and error markers record the repository-relative code
  location that emitted them. This durable workflow context is separate from
  OTel trace parenting and survives asynchronous handoffs by run identity.
- Historical run context may be reconstructed from stored observations. Never
  infer a historical code location when the original marker did not record one.
- Checkpoint execution, queue wait, time since prior marker, and handoff
  latency describe different intervals. Do not add them as if disjoint.
- Context Engine remains authoritative for canonical transcription stage
  state. Cross-system links are explicit Panoramic correlation records; legacy
  source-ID matches are fallback evidence.

## Calibrate before setting targets

Use operational runs to derive operating ranges. Inspect control runs
separately. Keep sample counts and workload/version segments visible, use
percentiles rather than normal-distribution assumptions, and do not set target
numbers from sparse or mixed cohorts. A target and Alert activation require an
explicit, versioned policy and an agreed sample/window rule. External Alert
delivery is not configured; active Alert state is visible in the dashboard.

Never place journey/run/source identifiers, titles, paths, or transcript data
in OTel metric labels or Alert labels.

## The Same Model for Work: Gates and Waits

Panoramic View measures workflows the machine runs. The same identities measure
work that people and agents do together:
[Gates and Waits](../../../docs/principles/gates-and-waits.md). A work item (a
pull request, a ticket) is the journey and the join key. Each gate is an owned
act stamped from a tool result, never an estimate. Wait is the time between
gates, and runs nest under the gate that made them.

- Read a work item's gates and runs as you'd read a journey: in order, on one
  time axis, with the wait between them visible.
- Rank spans by cost, then name whose they are to make cheaper.
- Keep the cohort rules: no targets from one run, percentiles, sample counts
  shown.
- The concept is shared. Each machine's gate files and run records stay on that
  machine.

## Open Contracts & Toolchain (`panoramicviewlabs`)

Panoramic View concepts are centralized as open, OTel-aligned contracts first
and thin language bindings second under
`https://github.com/panoramicviewlabs`:

- **`spec`**: Canonical semantic conventions (`semconv/panoramic.yaml`), Draft 2020-12 JSON Schemas (`event.v1`, `catalog.v1`, `proof.v1`, `gate.v1`, `slo.v1`), codegen (`scripts/generate.py`), and validators.
- **`panoramic` CLI (`panoramic-go`, `~/.local/bin/panoramic`)**: Shared Go CLI and SDK for `emit`, `gates stamp`, `ingest-pg`, `verify z3|diagrams|catalog`, and `env` propagation, plus `shell/panoramic.sh`.
- **Language packages**: `@panoramicviewlabs/core` (`panoramic-ts`), `panoramic_view` (`panoramic-rb`), `panoramic-view` (`panoramic-py`), and `panoramic-pg` append-only SQL views/triggers.

All implementations emit the same `panoramic.*` context/attributes alongside
native OpenTelemetry traces and stdlib primitives.

## Lessons From Activation (Z-357)

- **Check the operational run count first.** `"$MP" panoramic calibrate` reports
  it. While it is 0, there is no baseline: one control run is not a normal
  range. Don't derive or propose thresholds from control data.
- **The aggregate endpoint must fail closed.** It loads its bearer token at
  process start and refuses to start without it. Verify with three requests: no
  token and a wrong token get 401, the real token gets 200. An endpoint that
  accepts a wrong token is a finding, not a pass.
- **Never retry old failed jobs from the dashboard.** A failed job record can
  be stale: its asset may already be processed. Check the asset's current state
  first. Don't click Retry or Discard, and don't change job records; report
  what you found.
- **Context must survive every async handoff.** If a stage shows no
  journey/run IDs, look for a handoff that drops them before suspecting the
  stage itself.
- **Restart only through the authorized lifecycle** (the launchd jobs), and
  confirm the route responds afterward.
