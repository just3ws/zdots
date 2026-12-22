-- panoramic-pg 001_schema.sql
-- Namespaced, append-only PostgreSQL contract for Panoramic View.
-- All objects live inside the `panoramic` schema (namespace isolation).

BEGIN;

CREATE SCHEMA IF NOT EXISTS panoramic;

-- Shared immutability guard: evidence tables are append-only at the DB layer.
CREATE OR REPLACE FUNCTION panoramic.prevent_mutation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  RAISE EXCEPTION 'panoramic.% is append-only evidence (% not permitted)', TG_TABLE_NAME, TG_OP
    USING ERRCODE = '42501';
END;
$$;

CREATE TABLE IF NOT EXISTS panoramic.runs (
  run_id            TEXT PRIMARY KEY,
  journey_id        TEXT NOT NULL,
  correlation_id    TEXT,
  parent_run_id     TEXT REFERENCES panoramic.runs(run_id) ON DELETE RESTRICT,
  baseline_run_id   TEXT REFERENCES panoramic.runs(run_id) ON DELETE RESTRICT,
  workflow_id       TEXT NOT NULL,
  flow_id           TEXT NOT NULL,
  surface_flow_id   TEXT,
  contract_version  INTEGER NOT NULL DEFAULT 1 CHECK (contract_version >= 1),
  cohort            TEXT NOT NULL CHECK (cohort IN ('operational', 'control')),
  intent_id         TEXT,
  actor_kind        TEXT,
  trigger           TEXT,
  fixture_key       TEXT,
  service_name      TEXT NOT NULL,
  code_revision     TEXT,
  status            TEXT NOT NULL DEFAULT 'running'
                    CHECK (status IN ('running', 'held', 'completed', 'failed', 'canceled', 'interrupted', 'duplicate')),
  started_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  completed_at      TIMESTAMPTZ,
  path_duration_ms  DOUBLE PRECISION CHECK (path_duration_ms IS NULL OR path_duration_ms >= 0),
  extensions        JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE INDEX IF NOT EXISTS idx_panoramic_runs_journey
  ON panoramic.runs (journey_id, started_at);
CREATE INDEX IF NOT EXISTS idx_panoramic_runs_workflow_cohort
  ON panoramic.runs (workflow_id, flow_id, cohort, started_at);
CREATE INDEX IF NOT EXISTS idx_panoramic_runs_parent
  ON panoramic.runs (parent_run_id) WHERE parent_run_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_panoramic_runs_baseline
  ON panoramic.runs (baseline_run_id) WHERE baseline_run_id IS NOT NULL;

CREATE TABLE IF NOT EXISTS panoramic.observations (
  id                     BIGSERIAL PRIMARY KEY,
  observation_id         TEXT NOT NULL UNIQUE,
  observed_at            TIMESTAMPTZ NOT NULL,
  journey_id             TEXT NOT NULL,
  run_id                 TEXT NOT NULL REFERENCES panoramic.runs(run_id) ON DELETE RESTRICT,
  correlation_id         TEXT,
  workflow_id            TEXT NOT NULL,
  flow_id                TEXT NOT NULL,
  cohort                 TEXT NOT NULL CHECK (cohort IN ('operational', 'control')),
  checkpoint_id          TEXT NOT NULL,
  stage                  TEXT,
  component              TEXT,
  surface                TEXT,
  attempt                INTEGER NOT NULL DEFAULT 1 CHECK (attempt >= 1),
  outcome                TEXT NOT NULL,
  error_code             TEXT,
  exception_type         TEXT,
  exception_signature    TEXT,
  interrupt_kind         TEXT CHECK (interrupt_kind IS NULL OR interrupt_kind IN ('signal', 'timeout', 'backpressure', 'human_cancel', 'gate_hold')),
  boundary_pair_id       TEXT,
  boundary_role          TEXT CHECK (boundary_role IS NULL OR boundary_role IN ('ingress', 'egress', 'handoff', 'gate', 'checkpoint', 'interrupt', 'error')),
  boundary_uri           TEXT,
  gate_id                TEXT,
  gate_route_id          TEXT,
  gate_decision          TEXT,
  gate_disposition       TEXT CHECK (gate_disposition IS NULL OR gate_disposition IN ('continued', 'held', 'deferred', 'rejected', 'failed')),
  gate_reason_code       TEXT,
  gate_owner             TEXT,
  duration_ms            DOUBLE PRECISION CHECK (duration_ms IS NULL OR duration_ms >= 0),
  queue_wait_ms          DOUBLE PRECISION CHECK (queue_wait_ms IS NULL OR queue_wait_ms >= 0),
  time_since_previous_ms DOUBLE PRECISION CHECK (time_since_previous_ms IS NULL OR time_since_previous_ms >= 0),
  handoff_latency_ms     DOUBLE PRECISION CHECK (handoff_latency_ms IS NULL OR handoff_latency_ms >= 0),
  otel_trace_id          TEXT,
  otel_span_id           TEXT,
  otel_traceparent       TEXT,
  code_location          JSONB,
  workflow_context       JSONB NOT NULL DEFAULT '{}'::jsonb,
  extensions             JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE INDEX IF NOT EXISTS idx_panoramic_observations_run_time
  ON panoramic.observations (run_id, observed_at, id);
CREATE INDEX IF NOT EXISTS idx_panoramic_observations_journey
  ON panoramic.observations (journey_id, observed_at);
CREATE INDEX IF NOT EXISTS idx_panoramic_observations_calibration
  ON panoramic.observations (workflow_id, flow_id, cohort, checkpoint_id);
CREATE INDEX IF NOT EXISTS idx_panoramic_observations_boundary_pair
  ON panoramic.observations (boundary_pair_id) WHERE boundary_pair_id IS NOT NULL;

DROP TRIGGER IF EXISTS trg_panoramic_observations_immutable ON panoramic.observations;
CREATE TRIGGER trg_panoramic_observations_immutable
  BEFORE UPDATE OR DELETE ON panoramic.observations
  FOR EACH ROW EXECUTE FUNCTION panoramic.prevent_mutation();

CREATE TABLE IF NOT EXISTS panoramic.boundary_events (
  id               BIGSERIAL PRIMARY KEY,
  event_id         TEXT NOT NULL UNIQUE,
  observed_at      TIMESTAMPTZ NOT NULL,
  run_id           TEXT REFERENCES panoramic.runs(run_id) ON DELETE RESTRICT,
  journey_id       TEXT NOT NULL,
  boundary_pair_id TEXT NOT NULL,
  boundary_role    TEXT NOT NULL CHECK (boundary_role IN ('ingress', 'egress', 'handoff', 'gate', 'checkpoint', 'interrupt', 'error')),
  surface          TEXT NOT NULL,
  boundary_uri     TEXT NOT NULL,
  trigger          TEXT NOT NULL,
  actor_kind       TEXT NOT NULL,
  outcome          TEXT NOT NULL,
  interrupt_kind   TEXT CHECK (interrupt_kind IS NULL OR interrupt_kind IN ('signal', 'timeout', 'backpressure', 'human_cancel', 'gate_hold')),
  exception_type   TEXT,
  extensions       JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE INDEX IF NOT EXISTS idx_panoramic_boundary_events_pair
  ON panoramic.boundary_events (boundary_pair_id, observed_at);
CREATE INDEX IF NOT EXISTS idx_panoramic_boundary_events_run
  ON panoramic.boundary_events (run_id, observed_at) WHERE run_id IS NOT NULL;

DROP TRIGGER IF EXISTS trg_panoramic_boundary_events_immutable ON panoramic.boundary_events;
CREATE TRIGGER trg_panoramic_boundary_events_immutable
  BEFORE UPDATE OR DELETE ON panoramic.boundary_events
  FOR EACH ROW EXECUTE FUNCTION panoramic.prevent_mutation();

CREATE TABLE IF NOT EXISTS panoramic.correlations (
  id                 BIGSERIAL PRIMARY KEY,
  source_system      TEXT NOT NULL,
  external_entity_id TEXT NOT NULL,
  journey_id         TEXT NOT NULL,
  run_id             TEXT NOT NULL REFERENCES panoramic.runs(run_id) ON DELETE RESTRICT,
  correlation_id     TEXT NOT NULL,
  workflow_id        TEXT NOT NULL,
  flow_id            TEXT NOT NULL,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (source_system, external_entity_id, run_id)
);

CREATE INDEX IF NOT EXISTS idx_panoramic_correlations_journey
  ON panoramic.correlations (journey_id, created_at);
CREATE INDEX IF NOT EXISTS idx_panoramic_correlations_run
  ON panoramic.correlations (run_id);

CREATE TABLE IF NOT EXISTS panoramic.gate_stamps (
  id                BIGSERIAL PRIMARY KEY,
  work_item_id      TEXT NOT NULL,
  gate_id           TEXT NOT NULL,
  owner_role        TEXT NOT NULL,
  stamped_at        TIMESTAMPTZ NOT NULL,
  source_kind       TEXT NOT NULL CHECK (source_kind IN ('git_commit', 'pull_request', 'ci_run', 'backlog_ticket', 'panoramic_run', 'tool_log', 'clock')),
  source_ref        TEXT NOT NULL,
  run_id            TEXT REFERENCES panoramic.runs(run_id) ON DELETE RESTRICT,
  span_kind         TEXT NOT NULL DEFAULT 'gate_work' CHECK (span_kind IN ('gate_work', 'nested_run', 'grey_wait')),
  duration_ms       DOUBLE PRECISION CHECK (duration_ms IS NULL OR duration_ms >= 0),
  wait_ms           DOUBLE PRECISION CHECK (wait_ms IS NULL OR wait_ms >= 0),
  prior_stamped_at  TIMESTAMPTZ,
  correction_reason TEXT
);

CREATE INDEX IF NOT EXISTS idx_panoramic_gate_stamps_work_item
  ON panoramic.gate_stamps (work_item_id, stamped_at, id);
CREATE INDEX IF NOT EXISTS idx_panoramic_gate_stamps_run
  ON panoramic.gate_stamps (run_id) WHERE run_id IS NOT NULL;

DROP TRIGGER IF EXISTS trg_panoramic_gate_stamps_immutable ON panoramic.gate_stamps;
CREATE TRIGGER trg_panoramic_gate_stamps_immutable
  BEFORE UPDATE OR DELETE ON panoramic.gate_stamps
  FOR EACH ROW EXECUTE FUNCTION panoramic.prevent_mutation();

COMMIT;
