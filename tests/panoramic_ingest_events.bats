#!/usr/bin/env bats
# tests/panoramic_ingest_events.bats — PVL-009 contract tests for unified
# panoramic.event.v1 emission across ingest-media stages and carrier envs.

setup() {
  load "setup.bash"
  setup_environment
  ROOT="$REPO_ROOT"
  TMP_DIR="$(mktemp -d)"
  export PANORAMIC_SINK="$TMP_DIR/panoramic.jsonl"
}

teardown() {
  rm -rf "$TMP_DIR"
}

@test "panoramic events: stdlib fallback emits schema-valid panoramic.event.v1 and redacts error message" {
  run env PANORAMIC_NO_CLI_FALLBACK=1 PATH="/usr/bin:/bin" ruby -I "$ROOT/lib" -r zdots/panoramic_events -e '
    ok = Zdots::PanoramicEvents.emit_for_stage(
      media_source_id: "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee",
      stage: "cleaned",
      outcome: "ok",
      panoramic_context: {
        "panoramic_journey_id" => "11111111-2222-4333-8444-555555555555",
        "panoramic_run_id" => "22222222-3333-4444-8555-666666666666",
        "panoramic_correlation_id" => "33333333-4444-4555-8666-777777777777",
        "panoramic_workflow_id" => "zdots.ingest_media",
        "panoramic_flow_id" => "zdots.ingest_media.v1",
        "panoramic_run_class" => "control"
      },
      duration_ms: 12.5,
      trace_id: "0123456789abcdef0123456789abcdef",
      span_id: "0123456789abcdef",
      profile: "standard"
    )
    fail = Zdots::PanoramicEvents.emit_for_stage(
      media_source_id: "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee",
      stage: "distilled",
      outcome: "error",
      error_class: "RuntimeError"
    )
    puts "ok=#{ok} fail=#{fail}"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok=true fail=true"* ]]
  [ -f "$PANORAMIC_SINK" ]

  run python3 -c "
import json, os
lines = [json.loads(l) for l in open(os.environ['PANORAMIC_SINK']) if l.strip()]
assert len(lines) == 2, f'expected 2 events, got {len(lines)}'
ev1, ev2 = lines
for ev in lines:
    assert ev['schema_version'] == 'panoramic.event.v1'
    assert ev['service']['name'] == 'zdots'
    for req in ['observation_id', 'observed_at', 'journey_id', 'run_id', 'workflow_id', 'flow_id', 'cohort', 'checkpoint_id', 'outcome']:
        assert ev.get(req), f'missing {req}'
assert ev1['cohort'] == 'control'
assert ev1['checkpoint_id'] == 'ingest.stage.cleaned'
assert ev1['timing']['duration_ms'] == 12.5
assert ev2['checkpoint_id'] == 'ingest.stage.distilled'
assert ev2['error_code'] == 'RuntimeError'
schema_path = os.path.expanduser('~/github.com/Panoramic-View-Labs/spec/schemas/panoramic.event.v1.schema.json')
if os.path.exists(schema_path):
    import jsonschema
    schema = json.load(open(schema_path))
    for ev in lines:
        jsonschema.validate(ev, schema)
print('validated')
"
  [ "$status" -eq 0 ]
  [[ "$output" == *"validated"* ]]
}

@test "panoramic events: IngestMedia#stage delegates via panoramic CLI when present and preserves non-PHI failure" {
  local stub_bin="$TMP_DIR/bin"
  mkdir -p "$stub_bin"
  cat >"$stub_bin/panoramic" <<'EOS'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == "emit" ]]; then
  sink=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --sink) sink="$2"; shift 2 ;;
      *) shift ;;
    esac
  done
  payload="$(cat)"
  printf 'CLI:%s\n' "$payload" >> "$sink"
  exit 0
fi
exit 1
EOS
  chmod +x "$stub_bin/panoramic"

  run env PANORAMIC_BIN="$stub_bin/panoramic" ruby -I "$ROOT/lib" -e '
    require "zdots"
    require "zdots/jobs/ingest_media"

    FakeRow = Struct.new(:status) { def update(**); end }
    job = Zdots::Jobs::IngestMedia.allocate
    job.instance_variable_set(:@mid, "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee")
    job.instance_variable_set(:@profile, "standard")
    job.instance_variable_set(:@panoramic_context, {
      "panoramic_journey_id" => "11111111-2222-4333-8444-555555555555",
      "panoramic_run_id" => "22222222-3333-4444-8555-666666666666",
      "panoramic_run_class" => "operational"
    })
    job.define_singleton_method(:upsert_run) { |_mid, _stage, **_kw| FakeRow.new("pending") }

    job.send(:stage, "cleaned") { { path: nil, params: {} } }
    begin
      job.send(:stage, "distilled") { raise RuntimeError, "PHI_SECRET_TEXT" }
    rescue RuntimeError
    end
  '
  [ "$status" -eq 0 ]
  [ "$(grep -c '^CLI:' "$PANORAMIC_SINK")" -eq 2 ]
  run grep -c 'PHI_SECRET_TEXT' "$PANORAMIC_SINK"
  [ "$output" = "0" ]
  run grep -c '"error_code":"RuntimeError"' "$PANORAMIC_SINK"
  [ "$output" = "1" ]
}

@test "panoramic events: zdots-ingest-media reads PANORAMIC_* carrier env vars" {
  local fake_root="$TMP_DIR/zdots-root"
  mkdir -p "$fake_root/lib" "$fake_root/sbin"
  cp "$ROOT/lib/ytdlp.bash" "$fake_root/lib/ytdlp.bash"
  cat >"$fake_root/sbin/zdots-brain" <<'EOS'
#!/usr/bin/env bash
cat
EOS
  chmod +x "$fake_root/sbin/zdots-brain"

  local sample="$TMP_DIR/sample.txt"
  printf 'hello' >"$sample"

  run env ZDOTDIR="$fake_root" ZDOTS_INGEST_SOURCES_DIR="$TMP_DIR/sources" \
    PANORAMIC_JOURNEY_ID="11111111-2222-4333-8444-555555555555" \
    PANORAMIC_RUN_ID="22222222-3333-4444-8555-666666666666" \
    PANORAMIC_CORRELATION_ID="33333333-4444-4555-8666-777777777777" \
    PANORAMIC_WORKFLOW_ID="zdots.ingest_media" \
    PANORAMIC_FLOW_ID="zdots.ingest_media.v1" \
    PANORAMIC_COHORT="control" \
    "$ROOT/bin/zdots-ingest-media" "$sample" --label "carrier-probe"
  [ "$status" -eq 0 ]
  run python3 -c "
import json, sys
d = json.loads(sys.stdin.read())
assert d['panoramic_journey_id'] == '11111111-2222-4333-8444-555555555555'
assert d['panoramic_run_id'] == '22222222-3333-4444-8555-666666666666'
assert d['panoramic_correlation_id'] == '33333333-4444-4555-8666-777777777777'
assert d['panoramic_workflow_id'] == 'zdots.ingest_media'
assert d['panoramic_flow_id'] == 'zdots.ingest_media.v1'
assert d['panoramic_run_class'] == 'control'
print('env-ok')
" <<<"$output"
  [ "$status" -eq 0 ]
  [[ "$output" == *"env-ok"* ]]
}
