-- panoramic-pg 002_views.sql
-- Orthogonal rotation views over the append-only panoramic schema:
-- waterfall timelines, cohort-isolated calibration, boundary seam pairing,
-- Gates & Waits waterfalls, and pg_catalog foreign-key index cartography.

BEGIN;

-- 1. Run Waterfall: ordered checkpoints per run with inter-marker elapsed time.
CREATE OR REPLACE VIEW panoramic.v_run_waterfall AS
SELECT
  o.journey_id,
  o.run_id,
  o.id AS observation_seq,
  o.observation_id,
  o.observed_at,
  o.workflow_id,
  o.flow_id,
  o.cohort,
  o.checkpoint_id,
  o.stage,
  o.component,
  o.boundary_pair_id,
  o.boundary_role,
  o.gate_id,
  o.gate_disposition,
  o.outcome,
  o.duration_ms,
  o.queue_wait_ms,
  o.handoff_latency_ms,
  EXTRACT(EPOCH FROM (
    o.observed_at - LAG(o.observed_at) OVER (PARTITION BY o.run_id ORDER BY o.observed_at, o.id)
  )) * 1000.0 AS elapsed_since_prev_ms
FROM panoramic.observations o;

-- 2. Cohort Calibration: empirical percentiles isolated by (workflow_id, flow_id, cohort, checkpoint_id).
CREATE OR REPLACE VIEW panoramic.v_cohort_calibration AS
SELECT
  o.workflow_id,
  o.flow_id,
  o.cohort,
  o.checkpoint_id,
  COUNT(*) AS sample_count,
  COUNT(o.duration_ms) AS timed_count,
  MIN(o.duration_ms) AS min_duration_ms,
  PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY o.duration_ms) AS p50_duration_ms,
  PERCENTILE_CONT(0.90) WITHIN GROUP (ORDER BY o.duration_ms) AS p90_duration_ms,
  PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY o.duration_ms) AS p95_duration_ms,
  PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY o.duration_ms) AS p99_duration_ms,
  MAX(o.duration_ms) AS max_duration_ms
FROM panoramic.observations o
GROUP BY o.workflow_id, o.flow_id, o.cohort, o.checkpoint_id;

-- 3. Boundary Seam Pairing: detect open/unpaired circuit traces across seams.
CREATE OR REPLACE VIEW panoramic.v_boundary_pairs AS
SELECT
  b.boundary_pair_id,
  MIN(b.journey_id) AS journey_id,
  COUNT(*) AS event_count,
  ARRAY_AGG(b.boundary_role ORDER BY b.observed_at, b.id) AS roles,
  MIN(b.observed_at) AS first_observed_at,
  MAX(b.observed_at) AS last_observed_at,
  EXTRACT(EPOCH FROM (MAX(b.observed_at) - MIN(b.observed_at))) * 1000.0 AS span_ms,
  BOOL_OR(b.boundary_role = 'error') AS has_error,
  BOOL_OR(b.boundary_role = 'ingress') AND (BOOL_OR(b.boundary_role IN ('egress', 'error', 'interrupt'))) AS is_closed,
  BOOL_OR(b.boundary_role = 'interrupt') AS has_interrupt
FROM panoramic.boundary_events b
GROUP BY b.boundary_pair_id;

-- 4. Gates and Waits Waterfall: order delivery/machine gates and surface grey wait.
CREATE OR REPLACE VIEW panoramic.v_gates_and_waits AS
SELECT
  g.work_item_id,
  g.id AS stamp_seq,
  g.gate_id,
  g.owner_role,
  g.span_kind,
  g.source_kind,
  g.source_ref,
  g.run_id,
  g.stamped_at,
  g.duration_ms,
  COALESCE(
    g.wait_ms,
    GREATEST(
      0.0,
      EXTRACT(EPOCH FROM (
        g.stamped_at - LAG(g.stamped_at) OVER (PARTITION BY g.work_item_id ORDER BY g.stamped_at, g.id)
      )) * 1000.0 - COALESCE(g.duration_ms, 0.0)
    )
  ) AS inferred_wait_ms
FROM panoramic.gate_stamps g;

-- 5. Schema Cartography Audit: foreign-key constraints missing a leading supporting index.
CREATE OR REPLACE VIEW panoramic.v_cartography_fk_audit AS
SELECT
  ns.nspname AS schema_name,
  cls.relname AS table_name,
  con.conname AS fk_name,
  ARRAY_AGG(att.attname ORDER BY u.ord) AS fk_columns
FROM pg_constraint con
JOIN pg_class cls ON cls.oid = con.conrelid
JOIN pg_namespace ns ON ns.oid = cls.relnamespace
JOIN LATERAL UNNEST(con.conkey) WITH ORDINALITY AS u(attnum, ord) ON TRUE
JOIN pg_attribute att ON att.attrelid = cls.oid AND att.attnum = u.attnum
WHERE con.contype = 'f'
  AND ns.nspname NOT IN ('pg_catalog', 'information_schema')
  AND NOT EXISTS (
    SELECT 1
    FROM pg_index idx
    WHERE idx.indrelid = con.conrelid
      AND idx.indisvalid
      AND (idx.indkey::int2[])[0:array_length(con.conkey, 1) - 1] = con.conkey::int2[]
  )
GROUP BY ns.nspname, cls.relname, con.conname;

COMMIT;
