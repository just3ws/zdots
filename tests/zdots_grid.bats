#!/usr/bin/env bats
# tests/zdots_grid.bats - verify zdots grid CLI contract, fail-closed handling, and man page

setup() {
  load "setup.bash"
  setup_environment
  GRID_BIN="$REPO_ROOT/bin/zdots-grid"
  ZDOTS_BIN="$REPO_ROOT/bin/zdots"
  MAN_PAGE="$REPO_ROOT/man/man1/zdots-grid.1"
}

@test "zdots-grid: executable and wired through zdots dispatcher" {
  [ -x "$GRID_BIN" ]
  run "$ZDOTS_BIN" grid --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Ride the live 4D Panoramic View Grid"* ]]
  [[ "$output" == *"ride | tron"* ]]
}

@test "zdots-grid: ride opens Tron Grid Flythrough URL" {
  fake_open="$BATS_TEST_TMPDIR/fake_open"
  printf '#!/usr/bin/env sh\necho "OPEN:$1"\n' > "$fake_open"
  chmod +x "$fake_open"

  ZDOTS_GRID_BASE_URL="https://example.test" ZDOTS_GRID_OPEN_CMD="$fake_open" run "$GRID_BIN" ride
  [ "$status" -eq 0 ]
  [ "$output" = "OPEN:https://example.test/panoramic/orbit?mode=tron" ]
}

@test "zdots-grid: docs opens /_docs audit portal" {
  fake_open="$BATS_TEST_TMPDIR/fake_open"
  printf '#!/usr/bin/env sh\necho "OPEN:$1"\n' > "$fake_open"
  chmod +x "$fake_open"

  ZDOTS_GRID_BASE_URL="https://example.test" ZDOTS_GRID_OPEN_CMD="$fake_open" run "$GRID_BIN" docs
  [ "$status" -eq 0 ]
  [ "$output" = "OPEN:https://example.test/_docs" ]
}

@test "zdots-grid: rejects invalid time window cleanly" {
  run "$GRID_BIN" status --window 99y
  [ "$status" -eq 2 ]
  [[ "$output" == *"invalid window"* ]]
}

@test "zdots-grid: fails cleanly when Panoramic Grid endpoint is unreachable" {
  ZDOTS_GRID_BASE_URL="http://127.0.0.1:1" run "$GRID_BIN" status
  [ "$status" -eq 1 ]
  [[ "$output" == *"unreachable"* ]]
}

@test "zdots-grid: man page passes mandoc -Tlint" {
  [ -f "$MAN_PAGE" ]
  if command -v mandoc >/dev/null 2>&1; then
    run mandoc -Tlint "$MAN_PAGE"
    [ "$status" -eq 0 ]
  fi
}


@test "zdots-grid viewer opens @panoramicviewlabs/core/ui portable viewer URL" {
  ZDOTS_GRID_OPEN_CMD="echo" run "$GRID_BIN" viewer
  [ "$status" -eq 0 ]
  [[ "$output" == "https://panoramicviewlabs.github.io/viewer/" ]]
}

@test "zdots-grid open --portable respects ZDOTS_GRID_VIEWER_URL" {
  ZDOTS_GRID_VIEWER_URL="https://example.test/pvl-viewer/" ZDOTS_GRID_OPEN_CMD="echo" run "$GRID_BIN" open --portable
  [ "$status" -eq 0 ]
  [[ "$output" == "https://example.test/pvl-viewer/" ]]
}
