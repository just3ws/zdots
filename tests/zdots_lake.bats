#!/usr/bin/env bats
# tests/zdots_lake.bats — typed DuckDB+SQLite datalake, PHI boundary, triage & diff checks

setup() {
  load "setup.bash"
  setup_environment
  LAKE="$REPO_ROOT/bin/zdots-lake"
}

@test "zdots-lake --help succeeds quickly" {
  run "$LAKE" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"usage: zdots-lake"* ]]
}

@test "zdots-lake rejects unscrubbed collector-diag inputs and queries" {
  run "$LAKE" "SELECT * FROM read_ndjson_auto('/tmp/collector-diag.jsonl')"
  [ "$status" -eq 2 ]
  [[ "$output" == *"unscrubbed"* ]]

  run "$LAKE" compact --otlp-file "/tmp/collector-diag.jsonl" --db "$BATS_TEST_TMPDIR/db.duckdb"
  [ "$status" -eq 2 ]
}

@test "zdots-lake compact loads JSONL + SQLite + Parquet, diffs seams, triages offline, and bounds brief <=2KB" {
  local db="$BATS_TEST_TMPDIR/lake.duckdb"
  local pq="$BATS_TEST_TMPDIR/parquet"
  local hdb="$BATS_TEST_TMPDIR/history.sqlite3"
  local evfile="$BATS_TEST_TMPDIR/events.jsonl"
  local groma="$BATS_TEST_TMPDIR/groma.json"

  sqlite3 "$hdb" <<'SQL'
CREATE TABLE command_runs (id INTEGER PRIMARY KEY, session_id TEXT, ts INTEGER, cwd TEXT, cmd TEXT, args TEXT, exit_code INTEGER, duration_ms INTEGER, profile TEXT);
INSERT INTO command_runs (session_id, ts, cwd, cmd, args, exit_code, duration_ms, profile) VALUES ('s1', 1766435000, '/tmp', 'make check', '', 0, 120, 'home');
INSERT INTO command_runs (session_id, ts, cwd, cmd, args, exit_code, duration_ms, profile) VALUES ('s1', 1766435010, '/tmp', 'rails runner', '', 1, 450, 'home');
SQL

  cat >"$evfile" <<'JSONL'
{"schema_version":"panoramic.event.v1","observation_id":"obs-1","observed_at":"2026-12-22T22:00:00Z","journey_id":"j-1","run_id":"r-1","workflow_id":"media-publication","flow_id":"media-enrichment.v1","cohort":"operational","checkpoint_id":"worker.start","component":"ScanIntakeQueuesJob","surface":"job","outcome":"ok","boundary":{"pair_id":"pair-1","role":"ingress","uri":"job://scan"},"service":{"name":"media-pipeline"}}
{"schema_version":"panoramic.event.v1","observation_id":"obs-2","observed_at":"2026-12-22T22:00:01Z","journey_id":"j-1","run_id":"r-1","workflow_id":"media-publication","flow_id":"media-enrichment.v1","cohort":"operational","checkpoint_id":"worker.stop","component":"ScanIntakeQueuesJob","surface":"job","outcome":"held","boundary":{"pair_id":"pair-1","role":"interrupt","uri":"job://scan"},"interrupt":{"kind":"signal","signal":"SIGTERM"},"exception":{"type":"ActiveJob::Interrupted","signature":"ScanIntakeQueuesJob:SIGTERM"},"timing":{"duration_ms":1000.0},"service":{"name":"media-pipeline"}}
{"schema_version":"panoramic.event.v1","observation_id":"obs-3","observed_at":"2026-12-22T22:01:00Z","journey_id":"j-2","run_id":"r-2","workflow_id":"media-publication","flow_id":"media-enrichment.v1","cohort":"operational","checkpoint_id":"worker.boot","component":"BootLoader","surface":"job","outcome":"error","boundary":{"pair_id":"pair-2","role":"ingress","uri":"job://boot"},"exception":{"type":"LoadError","signature":"BootLoader:cannot_load_file"},"service":{"name":"media-pipeline"}}
JSONL

  cat >"$groma" <<'JSON'
{"flows":[{"id":"media-publication","steps":[{"component":"ScanIntakeQueuesJob","role":"ingress"},{"component":"PublishStep","role":"egress"}]}]}
JSON

  run "$LAKE" compact --db "$db" --events-file "$evfile" --otlp-file "$BATS_TEST_TMPDIR/none.jsonl" --history-db "$hdb" --parquet-dir "$pq"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"events_ingested": 3'* ]]
  [[ "$output" == *'"sqlite_history_cmds": 2'* ]]
  [ -d "$pq/dt=2026-12-22" ]

  run "$LAKE" anomalies --db "$db"
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.flagged_boundary_pairs | map(select(.boundary_pair_id == "pair-1" and .is_closed and .has_interrupt)) | length == 1' >/dev/null
  echo "$output" | jq -e '.flagged_boundary_pairs | map(select(.boundary_pair_id == "pair-2" and (.is_closed | not))) | length == 1' >/dev/null

  run "$LAKE" sync-seams --db "$db" --groma "$groma"
  [ "$status" -eq 0 ]
  run "$LAKE" diff --db "$db"
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.drift | map(select(.drift_kind == "uninstrumented_declared" and .component == "PublishStep")) | length == 1' >/dev/null
  echo "$output" | jq -e '.drift | map(select(.drift_kind == "shadow_runtime" and .component == "BootLoader")) | length == 1' >/dev/null

  run "$LAKE" triage --db "$db" --offline
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.evaluated >= 2' >/dev/null

  # Running triage again dedupes against known_incident_signatures
  run "$LAKE" triage --db "$db" --offline
  [ "$status" -eq 0 ]
  echo "$output" | jq -e '.deduped >= 2' >/dev/null

  run "$LAKE" brief --db "$db" --format markdown
  [ "$status" -eq 0 ]
  [ "${#output}" -le 2048 ]
  [[ "$output" == *"Panoramic Lake Evidence Brief"* ]]
}
