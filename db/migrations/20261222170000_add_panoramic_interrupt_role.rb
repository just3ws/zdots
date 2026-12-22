# frozen_string_literal: true

# Add interrupt boundary role, interrupt_kind, and exception taxonomy columns
# to panoramic schema and refresh panoramic.v_boundary_pairs (PVL-030).
Sequel.migration do
  up do
    run <<~SQL
      ALTER TABLE panoramic.observations
        ADD COLUMN IF NOT EXISTS exception_type TEXT,
        ADD COLUMN IF NOT EXISTS exception_signature TEXT,
        ADD COLUMN IF NOT EXISTS interrupt_kind TEXT;

      ALTER TABLE panoramic.observations DROP CONSTRAINT IF EXISTS observations_boundary_role_check;
      ALTER TABLE panoramic.observations
        ADD CONSTRAINT observations_boundary_role_check
        CHECK (boundary_role IS NULL OR boundary_role IN ('ingress', 'egress', 'handoff', 'gate', 'checkpoint', 'interrupt', 'error'));

      ALTER TABLE panoramic.observations DROP CONSTRAINT IF EXISTS observations_interrupt_kind_check;
      ALTER TABLE panoramic.observations
        ADD CONSTRAINT observations_interrupt_kind_check
        CHECK (interrupt_kind IS NULL OR interrupt_kind IN ('signal', 'timeout', 'backpressure', 'human_cancel', 'gate_hold'));

      ALTER TABLE panoramic.boundary_events
        ADD COLUMN IF NOT EXISTS interrupt_kind TEXT,
        ADD COLUMN IF NOT EXISTS exception_type TEXT;

      ALTER TABLE panoramic.boundary_events DROP CONSTRAINT IF EXISTS boundary_events_boundary_role_check;
      ALTER TABLE panoramic.boundary_events
        ADD CONSTRAINT boundary_events_boundary_role_check
        CHECK (boundary_role IN ('ingress', 'egress', 'handoff', 'gate', 'checkpoint', 'interrupt', 'error'));

      ALTER TABLE panoramic.boundary_events DROP CONSTRAINT IF EXISTS boundary_events_interrupt_kind_check;
      ALTER TABLE panoramic.boundary_events
        ADD CONSTRAINT boundary_events_interrupt_kind_check
        CHECK (interrupt_kind IS NULL OR interrupt_kind IN ('signal', 'timeout', 'backpressure', 'human_cancel', 'gate_hold'));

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
    SQL
  end

  down do
    run <<~SQL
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
        BOOL_OR(b.boundary_role = 'ingress') AND (BOOL_OR(b.boundary_role IN ('egress', 'error'))) AS is_closed
      FROM panoramic.boundary_events b
      GROUP BY b.boundary_pair_id;
    SQL
  end
end
