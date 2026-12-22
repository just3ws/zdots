# frozen_string_literal: true

# Install the canonical panoramic-pg schema, immutability triggers, and 5
# analytical views into the `panoramic` PostgreSQL schema.
Sequel.migration do
  up do
    sql_dir = File.expand_path("../../etc/panoramic/sql", __dir__)
    # Sequel wraps migrations in its own transaction, so strip outer BEGIN/COMMIT.
    run File.read(File.join(sql_dir, "001_schema.sql")).gsub(/^\s*(?:BEGIN|COMMIT);\s*$/i, "")
    run File.read(File.join(sql_dir, "002_views.sql")).gsub(/^\s*(?:BEGIN|COMMIT);\s*$/i, "")

    run <<~SQL
      DO $$
      BEGIN
        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zdots_ro') THEN
          GRANT USAGE ON SCHEMA panoramic TO zdots_ro;
          GRANT SELECT ON ALL TABLES IN SCHEMA panoramic TO zdots_ro;
        END IF;

        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zdots_reader') THEN
          GRANT USAGE ON SCHEMA panoramic TO zdots_reader;
          GRANT SELECT ON ALL TABLES IN SCHEMA panoramic TO zdots_reader;
        END IF;

        IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'zdots_rw') THEN
          GRANT USAGE ON SCHEMA panoramic TO zdots_rw;
          GRANT SELECT ON ALL TABLES IN SCHEMA panoramic TO zdots_rw;
          GRANT INSERT, UPDATE ON panoramic.runs, panoramic.correlations, panoramic.gate_stamps TO zdots_rw;
          GRANT INSERT ON panoramic.observations, panoramic.boundary_events TO zdots_rw;
          GRANT EXECUTE ON FUNCTION panoramic.prevent_mutation() TO zdots_rw;
        END IF;
      END
      $$;
    SQL
  end

  down do
    run "DROP SCHEMA IF EXISTS panoramic CASCADE"
  end
end
