#!/usr/bin/env bats
# Machine-validate build-time D2/Graphviz SVGs in docs/diagrams/svg/ against
# their sources in docs/diagrams/. Skips cleanly when d2 is unavailable.

setup() {
  ZDOTDIR="${ZDOTDIR:-$(cd "$(dirname "$BATS_TEST_FILENAME")/.." && pwd)}"
}

@test "zdots-diagrams --help exits 0" {
  run "$ZDOTDIR/bin/zdots-diagrams" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"zdots-diagrams"* ]]
}

@test "committed D2 SVGs match docs/diagrams/*.d2 sources" {
  if ! command -v d2 >/dev/null 2>&1; then
    skip "d2 not installed"
  fi
  run "$ZDOTDIR/bin/zdots-diagrams" check
  [ "$status" -eq 0 ]
}
