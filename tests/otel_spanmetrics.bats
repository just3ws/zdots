#!/usr/bin/env bats
# tests/otel_spanmetrics.bats — spanmetrics' duration buckets resolve long jobs.
# A 10s top bucket put every run of a 20s-to-6min job (a test suite, a data sync)
# in the overflow bucket, so their histograms could not tell 24s from 6 minutes.

setup() {
  load "setup.bash"
  setup_environment
}

buckets() {
  ruby -ryaml -e 'puts YAML.safe_load_file(ARGV[0]).dig("connectors", "spanmetrics", "histogram", "explicit", "buckets")' \
    "$REPO_ROOT/etc/otel-collector.yaml"
}

@test "spanmetrics buckets reach 10 minutes, in steps a long job can be ranked by" {
  run buckets
  [ "$status" -eq 0 ]
  for b in 5ms 100ms 1s 10s 30s 1m 2m 5m 10m; do
    printf '%s\n' "$output" | grep -qx "$b" || { echo "missing bucket: $b"; false; }
  done
}

@test "spanmetrics buckets stay few: the duration histogram is the costliest series (Z-156)" {
  run buckets
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l)" -le 16 ]
}
