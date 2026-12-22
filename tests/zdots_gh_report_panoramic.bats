#!/usr/bin/env bats

setup() {
  load "setup.bash"
  setup_environment
  skip_in_ci
  command -v uv >/dev/null 2>&1 || skip "uv not installed"
  command -v duckdb >/dev/null 2>&1 || skip "duckdb not installed"
  TMP_DIR="$(mktemp -d)"
}

teardown() {
  rm -rf "$TMP_DIR"
}

@test "zdots-gh report.py emits panoramic.event.v1 via panoramic-view with carrier propagation" {
  local db="$TMP_DIR/gh.duckdb"
  local md="$TMP_DIR/report.md"
  local sink="$TMP_DIR/events.jsonl"

  duckdb "$db" <<'SQL'
CREATE TABLE prs(repo_name VARCHAR, number INT, state VARCHAR, is_bot BOOLEAN, author VARCHAR, created_at TIMESTAMP, thread_count INT);
CREATE TABLE issues(id INT);
CREATE TABLE test_resonance(resonance_ratio DOUBLE);
CREATE TABLE issue_lifecycle(total_lead_time_hours DOUBLE, spec_to_code_hours DOUBLE, code_to_merge_hours DOUBLE);
CREATE TABLE first_review_latency(hours_to_first_review DOUBLE);
CREATE TABLE process_leakage(repo_name VARCHAR, number INT, author VARCHAR, ci_state VARCHAR, review_count INT);
CREATE TABLE developer_mobility(author VARCHAR, repo_count INT, total_prs INT);
CREATE TABLE issue_linger(title VARCHAR, days_open INT, author VARCHAR, repo_name VARCHAR);
CREATE TABLE shadow_stakeholders(actor VARCHAR, social_touches INT, authored_prs INT);
SQL

  run env \
    PANORAMIC_SINK="$sink" \
    PANORAMIC_JOURNEY_ID="j-gh-001" \
    PANORAMIC_RUN_ID="r-gh-001" \
    PANORAMIC_CORRELATION_ID="corr-gh-001" \
    uv run --quiet --with duckdb --with "panoramic-view @ git+https://github.com/panoramicviewlabs/panoramic-py.git" \
    python "$REPO_ROOT/etc/zdots-gh/report.py" \
    --owner acme --db "$db" --asset-dir "$REPO_ROOT/etc/zdots-gh" --md "$md"
  [ "$status" -eq 0 ]
  [ -s "$md" ]
  [ -s "$sink" ]

  run jq -r '[.schema_version, .journey_id, .run_id, .correlation_id, .workflow_id, .checkpoint_id, .service.name, .attrs.owner] | join("|")' "$sink"
  [ "$status" -eq 0 ]
  [ "$output" = "panoramic.event.v1|j-gh-001|r-gh-001|corr-gh-001|zdots.gh.report|report.render|zdots-gh|acme" ]
}
