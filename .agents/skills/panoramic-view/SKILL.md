---
name: panoramic-view
description: Inspect, compare, and calibrate durable Panoramic View workflow evidence, operate the Pavel specialist role across harnesses (Antigravity, Codex, Claude Code, Gemini CLI, Oh-My-Pi), and keep operational feedback aligned without starting processing workers or mixing control runs into operational measurements.
---

# Panoramic View (and Pavel Role Contract)

Panoramic View is the system-cartography and permanent process-instrumentation method. **Panoramic View Labs (`PVL`, pronounced "Pavel")** is the open specification and toolchain initiative, **`zdots`** is the root local platform, and **Pavel** is the Panoramic View specialist agent persona operating across harnesses.

The synthetic tracer is the control test for this instrumentation, not a separate measurement path. Ordinary eligible runs emit the same versioned evidence envelope (`panoramic.event.v1`).

## Check What Is Available Here

Inspect evidence using only what exists in the current workspace or on `PATH`:

1. **Application pipeline CLI (`mp` / `bin/mp`):**
```zsh
if command -v mp >/dev/null 2>&1; then
  MP=mp
elif [ -x bin/mp ]; then
  MP=bin/mp
else
  MP=
fi
```
2. **Open PVL CLI (`panoramic`) and `spec`:** Check `command -v panoramic` (`panoramic otel-project`, `panoramic ingest-pg`, `panoramic gates stamp`, `panoramic verify z3|diagrams|catalog`) or local `spec` (`make proof-lab`, `make showcase`, `make validate`).

If the requested runtime (`MP` for `media-pipeline` or `panoramic` for PVL contracts) is missing on this machine, say so in one line and stop. Never install `media-pipeline`, start Context Engine workers, or fabricate data to stand in for missing evidence.

## Read Workflow Evidence

When `MP` is available:
- `"$MP" panoramic runs [limit]` lists run, journey, workflow, contract, and run class.
- `"$MP" panoramic journey <journey-uuid>` walks a journey's executions and ordered checkpoint evidence.
- `"$MP" panoramic compare <baseline-run-uuid> <candidate-run-uuid>` compares aligned checkpoint IDs.
- `"$MP" panoramic calibrate <workflow-id> [--flow <flow-id>] [--class operational|control] [--since ISO8601]` reports sample counts, distributions, and route reasons (`operational` is the default cohort).
- `"$MP" panoramic evaluate-slos` stores the configured policy-window evaluation.
- `/panoramic`, `/panoramic/compare`, and `/panoramic/orbit` (`?mode=tron` for Tron Grid Flythrough) render the same run, comparison, and calibration services.

When `zdots grid` or open `panoramic` tooling is available:
- `zdots grid` (`status`, `ride`/`tron`, `open`, `docs`, `record`, `viewer`) provides the read-only `zdots` control-plane CLI for epistemic node health, gate pass-throughs, and portable viewer launch.
- `panoramic otel-project` and `panoramic ingest-pg` project vanilla OTLP JSON into `panoramic.event.v1` and PostgreSQL views (`v_run_waterfall`, `v_cohort_calibration`, `v_boundary_pairs`, `v_gates_and_waits`).

These inspection commands must stay read-only on production workflows. Do not invoke `zdots-ctx worker status` to check health (it starts a worker); use `zdots-worker status` or `zsvc status worker`.

## Interpret Identifiers and Outcomes

- `journey_id` is the stable work-item lifecycle identity.
- `run_id` is one execution; completed work processed again gets another run.
- `correlation_id` follows asynchronous jobs and downstream replies. It is not the OTel `trace_id`.
- `flow_id` is an immutable workflow contract version; `workflow_id` groups comparable versions.
- Record eligible/continued/offramp counts on a gate's decision result, never its entry marker. Surface holds, deferred work, and empty operational windows (`NO DATA`) explicitly.
- Historical context may be reconstructed from stored observations; never infer a historical code location when the original marker did not record one.
- Keep checkpoint execution, queue wait, time since prior marker, and handoff latency distinct; do not add overlapping intervals as disjoint.
- Context Engine remains authoritative for canonical transcription stage state in `media-pipeline`. Cross-system links use explicit Panoramic correlation records.

## Calibrate Before Setting Targets

Use `operational` runs to derive operating ranges. Inspect `control` runs separately (`cohort=control`). Keep sample counts and workload/version segments visible, use empirical percentiles (`p50`/`p90`/`p95`/`p99`) instead of assuming normality, and never set SLO targets from sparse, mixed, or single-control-run cohorts. Never place journey/run/source IDs, titles, file paths, or transcript data in OTel metric or alert labels.

## The Same Model for Work: Gates and Waits

Panoramic View measures machine workflows; **Gates and Waits** (`docs/principles/gates-and-waits.md` in `zdots` and `panoramicviewlabs/spec`) applies the exact same identities (`journey_id`, `gate_id`, `owner`, `duration_ms`, `wait_ms`) to human and agent delivery work:

- Stamp concrete, tool-verified gate acts with `panoramic gates stamp --work-item <ID> --gate <gate> --owner <role-or-harness>`.
- Read a work item's gates and runs in order on one time axis, keeping grey wait visible between gates.
- Keep machine gate records local to the machine that produced them unless exported as sanitized fixtures.

## Pavel Cross-Harness Reasoning & Feedback (`agy`, `codex`, `claude`, `gm`, `zomp`)

Any agent acting as **Pavel** across Antigravity (`agy`), Codex CLI (`codex`), Claude Code (`claude`), Gemini CLI (`gm`), or Oh-My-Pi (`zomp`) uses the same durable feedback and context seams:

1. **Read context before investigating:** Check repo `AGENTS.md`, `zdots-ctx query` / `hydrate` (or `ctx-mcp`), `panoramicviewlabs/spec`, and the latest handoff in `~/.config/adots/handoffs/`.
2. **Do not use retired bus commands:** `zdots-bus` and `zdots-ctx bus-post` / `bus-read` were retired in `zdots` commit `1eca3643`. Coordinate asynchronously through `backlog/`, `~/.config/adots/handoffs/YYYY-MM-DD.md`, `zdots-issue`, and `zdots-ctx`.
3. **Log and query operational feedback:**
   - File friction, errors, or missing capabilities via `zdots-issue --type error|request|friction` (persists to `operational_feedback` + `backlog/`).
   - Inspect aggregated pattern recommendations with `zdots-ctx recommend` (or `ctx-mcp` `ctx_recommendations`) before repeating known workarounds.
4. **Attribute handoffs and follow shared rules:** Tag gate stamps with the executing harness (`--owner codex`, `claude`, `agy`, `gm`, `zomp`, or `pavel`), follow zero-AI-attribution rules with sole authorship `Mike Hall <mike@just3ws.com>`, avoid em dashes (`U+2014`), and commit signed (`-S`).

## Open Contracts & Toolchain (`panoramicviewlabs`)

Panoramic View concepts are centralized as open, OTel-aligned contracts first and thin language bindings second under `https://github.com/panoramicviewlabs`:

- **`spec`**: Canonical semantic conventions (`semconv/panoramic.yaml`), Draft 2020-12 JSON Schemas (`event.v1`, `catalog.v1`, `proof.v1`, `gate.v1`, `slo.v1`), codegen (`scripts/generate.py`), `examples/zero-sdk/`, `examples/proof-lab/`, and validators.
- **`panoramic` CLI (`panoramic-go`, `~/.local/bin/panoramic`)**: Shared Go CLI and SDK for `emit`, `otel-project`, `gates stamp`, `ingest-pg`, `verify z3|diagrams|catalog`, and `env` propagation, plus `shell/panoramic.sh`.
- **Language packages**: `@panoramicviewlabs/core` (`panoramic-ts`), `panoramic_view` (`panoramic-rb`), `panoramic-view` (`panoramic-py`), and `panoramic-pg` append-only SQL views and triggers.

## Lessons From Activation (Z-357)

- **Check operational run count first:** Zero operational runs means no baseline; never derive targets from control runs.
- **Aggregate endpoints must fail closed:** Verify missing token gets `401`, wrong token gets `401`, and valid bearer token gets `200`.
- **Never retry stale failed jobs from dashboards:** Inspect current asset state before assuming a stale job record reflects active failure.
- **Context must survive async handoffs:** Missing `journey_id` or `run_id` points to a propagation gap at a boundary seam.
- **Restart only through authorized lifecycle managers** (`launchd` / `zsvc`) and confirm route health afterward.
