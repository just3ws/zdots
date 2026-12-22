#!/usr/bin/env bats

setup() {
  load "setup.bash"
  setup_environment
  INGEST_BIN="$REPO_ROOT/bin/zdots-panoramic-ingest"
  TMP_DIR="$(mktemp -d)"
}

teardown() {
  rm -rf "$TMP_DIR"
}

@test "zdots-panoramic-ingest --help answers safely with usage" {
  run "$INGEST_BIN" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: zdots-panoramic-ingest"* ]]
  [[ "$output" == *"--dry-run"* ]]
}

@test "zdots-panoramic-ingest exits 0 cleanly when default sink does not exist" {
  PANORAMIC_SINK="$TMP_DIR/missing-default.jsonl" run "$INGEST_BIN"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to ingest"* ]]
}

@test "zdots-panoramic-ingest fails when explicit --file is missing" {
  run "$INGEST_BIN" --file "$TMP_DIR/explicit-missing.jsonl"
  [ "$status" -ne 0 ]
  [[ "$output" == *"not found"* ]]
}

@test "zdots-panoramic-ingest --dry-run generates SQL for panoramic.event.v1 JSONL" {
  local pbin
  pbin="$(command -v panoramic 2>/dev/null || printf '%s/.local/bin/panoramic' "$HOME")"
  [ -x "$pbin" ] || skip "panoramic binary not installed"

  local sink="$TMP_DIR/events.jsonl"
  PANORAMIC_SINK="$sink" "$pbin" emit \
    -journey "j-test-001" \
    -run "r-test-001" \
    -workflow "zdots.ingest_media" \
    -flow "zdots.ingest_media.v1" \
    -checkpoint "probe" \
    -service "zdots" \
    -outcome "ok"

  run "$INGEST_BIN" --dry-run --file "$sink"
  [ "$status" -eq 0 ]
  [[ "$output" == *"panoramic.runs"* ]]
  [[ "$output" == *"panoramic.observations"* ]]
  [[ "$output" == *"j-test-001"* ]]
}

@test "zdots-panoramic-ingest dry-run SQL applies cleanly inside rolled-back my transaction and views resolve" {
  skip_in_ci
  command -v psql >/dev/null 2>&1 || skip "psql not installed"
  psql -w -d my -Atc "SELECT 1 FROM information_schema.schemata WHERE schema_name = 'panoramic'" 2>/dev/null | grep -q '^1$' \
    || skip "panoramic schema not migrated in my"

  local pbin
  pbin="$(command -v panoramic 2>/dev/null || printf '%s/.local/bin/panoramic' "$HOME")"
  [ -x "$pbin" ] || skip "panoramic binary not installed"

  local sink="$TMP_DIR/live.jsonl"
  PANORAMIC_SINK="$sink" "$pbin" emit \
    -journey "j-bats-rollback" \
    -run "r-bats-rollback" \
    -workflow "zdots.ingest_media" \
    -flow "zdots.ingest_media.v1" \
    -checkpoint "probe" \
    -service "zdots" \
    -outcome "ok"

  local sql_file="$TMP_DIR/rollback_check.sql"
  {
    printf 'BEGIN;\n'
    "$INGEST_BIN" --dry-run --file "$sink" | sed '/^[[:space:]]*BEGIN;[[:space:]]*$/d;/^[[:space:]]*COMMIT;[[:space:]]*$/d'
    printf "SELECT count(*) FROM panoramic.v_run_waterfall WHERE run_id = 'r-bats-rollback';\n"
    printf 'ROLLBACK;\n'
  } > "$sql_file"

  run psql -w -v ON_ERROR_STOP=1 -At -d my -f "$sql_file"
  [ "$status" -eq 0 ]
  [[ "$output" == *"1"* ]]
}
