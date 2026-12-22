#!/usr/bin/env bats
# tests/otel_work_ext.bats — the work extension's collector hook (otel.d `extend:`).
# A tenant adds its own processors, file exporters and pipelines without editing
# the public base: each extension pipeline is fed from the base pipeline of its
# signal through a forward connector, so it only ever sees scrubbed telemetry,
# and nothing it declares can replace or reroute a base component.

setup() {
  load "setup.bash"
  setup_environment
  export ZDOTS_WORK_EXT="$BATS_TEST_TMPDIR/ext"
  mkdir -p "$ZDOTS_WORK_EXT/otel.d"
  OUT="$BATS_TEST_TMPDIR/generated.yaml"
}

compile() {
  run env ZDOTDIR="$REPO_ROOT" ZDOTS_WORK_EXT="$ZDOTS_WORK_EXT" \
    "$REPO_ROOT/libexec/zdots-otel-phi-compile" --no-probe -o "$OUT"
}

# Print a value from the generated config: q 'service.pipelines.traces.exporters'
q() {
  ruby -ryaml -rjson -e 'v = ARGV[1].split(".").reduce(YAML.safe_load_file(ARGV[0])) { |h, k| h.is_a?(Hash) ? h[k] : nil }; puts v.is_a?(String) ? v : JSON.generate(v)' "$OUT" "$1"
}

frag() { cat > "$ZDOTS_WORK_EXT/otel.d/$1.yaml"; }

tenant_traces() {
  frag tenant <<'YAML'
extend:
  processors:
    filter/tenant-only:
      error_mode: ignore
      traces:
        span:
          - 'resource.attributes["service.name"] != "tenant-tool"'
  exporters:
    file/tenant:
      path: "${env:HOME}/.local/state/zsh/collector-tenant.json"
  pipelines:
    traces/tenant:
      processors: [filter/tenant-only]
      exporters: [file/tenant]
YAML
}

@test "an extension pipeline is fed from the scrubbed base pipeline through a forward connector" {
  tenant_traces
  compile
  [ "$status" -eq 0 ]
  [ "$(q 'service.pipelines.traces/tenant.receivers')" = '["forward/ext-traces"]' ]
  q 'service.pipelines.traces.exporters' | grep -q '"forward/ext-traces"'
  [ "$(q 'connectors.forward/ext-traces')" = '{}' ]
  # The base pipeline keeps its own scrub first; the extension pipeline gets redaction too.
  q 'service.pipelines.traces.processors' | grep -q '"redaction/phi"'
  [ "$(q 'service.pipelines.traces/tenant.processors')" = '["redaction/phi","filter/tenant-only"]' ]
  [ "$(q 'exporters.file/tenant.path')" = '${env:HOME}/.local/state/zsh/collector-tenant.json' ]
}

@test "the compiled config with an extension validates in the real collector" {
  bin="$HOME/.local/bin/otelcol-contrib"
  [ -x "$bin" ] || skip "otelcol-contrib not installed"
  tenant_traces
  compile
  [ "$status" -eq 0 ]
  run "$bin" validate --config "$OUT"
  [ "$status" -eq 0 ]
}

@test "an extension can't replace a base processor, exporter or pipeline" {
  frag clash <<'YAML'
extend:
  exporters:
    file:
      path: /tmp/elsewhere.json
YAML
  compile
  [ "$status" -ne 0 ]
  [[ "$output" == *"exporters.file already exists in the base config"* ]]
}

@test "an extension exports only to local files or debug, never over the network" {
  frag net <<'YAML'
extend:
  exporters:
    otlp_http/out:
      endpoint: https://collector.example.com
  pipelines:
    traces/out:
      exporters: [otlp_http/out]
YAML
  compile
  [ "$status" -ne 0 ]
  [[ "$output" == *"otlp_http/out: an extension exporter must be file or debug"* ]]
}

@test "an extension pipeline is named by its signal, can't set receivers and can't be a raw /diag tap" {
  frag badname <<'YAML'
extend:
  pipelines:
    spans/tenant:
      exporters: [debug]
YAML
  compile
  [ "$status" -ne 0 ]
  [[ "$output" == *"spans/tenant: an extension pipeline is traces/<name>, logs/<name> or metrics/<name>"* ]]

  frag badname <<'YAML'
extend:
  pipelines:
    traces/raw:
      receivers: [otlp]
      exporters: [debug]
YAML
  compile
  [ "$status" -ne 0 ]
  [[ "$output" == *"traces/raw: an extension pipeline can't set receivers"* ]]

  frag badname <<'YAML'
extend:
  pipelines:
    traces/x/diag:
      exporters: [debug]
YAML
  compile
  [ "$status" -ne 0 ]
  [[ "$output" == *"traces/x/diag: an extension pipeline can't be a /diag tap"* ]]
}

@test "spanmetrics_dimensions appends dimensions to the base spanmetrics connector, once each" {
  frag dims <<'YAML'
spanmetrics_dimensions: [pv.gate_id, pv.stage]
YAML
  compile
  [ "$status" -eq 0 ]
  dims="$(q 'connectors.spanmetrics.dimensions')"
  [[ "$dims" == *'{"name":"pv.gate_id"}'* ]]
  [ "$(printf '%s' "$dims" | grep -o '"pv.stage"' | wc -l | tr -d ' ')" = 1 ]
}

@test "with no extension, the compiled config has no forward connector" {
  compile
  [ "$status" -eq 0 ]
  [ "$(q 'connectors.forward/ext-traces')" = 'null' ]
}

@test "base config includes post-scrub traces/panoramic tap and local otel.d loads cleanly" {
  export ZDOTS_LOCAL_OTEL_EXT="$BATS_TEST_TMPDIR/local-ext"
  mkdir -p "$ZDOTS_LOCAL_OTEL_EXT/otel.d"
  cat > "$ZDOTS_LOCAL_OTEL_EXT/otel.d/local-smoke.yaml" <<'YAML'
cors_origins:
  - "https://panoramicviewlabs.localhost"
YAML
  run env ZDOTDIR="$REPO_ROOT" ZDOTS_WORK_EXT="$ZDOTS_WORK_EXT" ZDOTS_LOCAL_OTEL_EXT="$ZDOTS_LOCAL_OTEL_EXT" \
    "$REPO_ROOT/libexec/zdots-otel-phi-compile" --no-probe -o "$OUT"
  [ "$status" -eq 0 ]
  [ "$(q 'service.pipelines.traces/panoramic.receivers')" = '["forward/panoramic"]' ]
  q 'service.pipelines.traces/panoramic.processors' | grep -q '"redaction/phi"'
  q 'receivers.otlp.protocols.http.cors.allowed_origins' | grep -q 'panoramicviewlabs.localhost'
}
