#!/usr/bin/env bats
# tests/otel_smoke.bats — otel-smoke --verify reads back from Jaeger and the
# collector's log file. curl and sleep are stubbed; no live service is needed.

setup() {
  load "setup.bash"
  setup_environment
  TEST_TMP="$(mktemp -d)"
  STUB_BIN="$TEST_TMP/bin"
  mkdir -p "$STUB_BIN" "$TEST_TMP/home/.local/state/zsh"
  export CURL_LOG="$TEST_TMP/curl.log"
  export STUB_SPANS="${STUB_SPANS:-5}"

  # curl stub: OTLP posts print a 200 code; the Jaeger trace lookup returns
  # STUB_SPANS spans for whatever trace id it is asked about.
  cat >"$STUB_BIN/curl" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$CURL_LOG"
for a in "$@"; do
  case "$a" in
    */api/v3/traces/*)
      spans=""
      for ((i = 0; i < STUB_SPANS; i++)); do spans+="${spans:+,}{\"spanId\":\"s$i\"}"; done
      printf '{"result":{"resourceSpans":[{"scopeSpans":[{"spans":[%s]}]}]}}' "$spans"
      exit 0 ;;
  esac
done
printf '200'
SH
  printf '#!/bin/sh\nexit 0\n' >"$STUB_BIN/sleep"
  chmod +x "$STUB_BIN/curl" "$STUB_BIN/sleep"
}

teardown() {
  rm -rf "$TEST_TMP"
}

_run_verify() {
  run env PATH="$STUB_BIN:$PATH" HOME="$TEST_TMP/home" \
    ZDOTS_JAEGER_ENDPOINT="http://127.0.0.1:59990" \
    "$REPO_ROOT/libexec/otel-smoke" --verify
}

@test "otel-smoke: help names Jaeger, not the retired backend" {
  run "$REPO_ROOT/libexec/otel-smoke" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *Jaeger* ]]
  [[ "$output" != *OpenObserve* ]]
}

@test "otel-smoke --verify: queries Jaeger for the trace it sent" {
  _run_verify
  grep -q '127.0.0.1:59990/api/v3/traces/' "$CURL_LOG"
  ! grep -q ':5080' "$CURL_LOG"
}

@test "otel-smoke --verify: passes when Jaeger and the log file both hold the trace" {
  # Pre-seed the log file with a line that matches any trace id the run uses.
  cat >"$STUB_BIN/openssl" <<'SH'
#!/bin/sh
# Deterministic ids: 16 bytes -> 32 hex chars, 8 bytes -> 16 hex chars.
case "$3" in 16) printf 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\n' ;; *) printf 'bbbbbbbbbbbbbbbb\n' ;; esac
SH
  chmod +x "$STUB_BIN/openssl"
  printf '{"traceId":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}\n' \
    >"$TEST_TMP/home/.local/state/zsh/collector-logs.json"
  _run_verify
  [ "$status" -eq 0 ]
  [[ "$output" == *"spans=5"* ]]
  [[ "$output" == *OK* ]]
}

@test "otel-smoke --verify: fails when Jaeger has no spans for the trace" {
  STUB_SPANS=0
  _run_verify
  [ "$status" -eq 1 ]
  [[ "$output" == *FAIL* ]]
}
