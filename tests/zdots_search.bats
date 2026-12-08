#!/usr/bin/env bats

setup() {
  load "setup.bash"
  setup_environment
  BIN="$REPO_ROOT/bin/zdots-search"
  STUB_DIR="$BATS_TEST_TMPDIR/stub-bin"
  mkdir -p "$STUB_DIR" "$BATS_TEST_TMPDIR/docs"

  : > "$BATS_TEST_TMPDIR/docs/keep.txt"
  cat > "$STUB_DIR/nogon" <<EOF
#!/usr/bin/env bash
case "\$1" in
  list-urls)
    printf 'https://example.com/\n'
    printf 'file://%s/docs/keep.txt\n' "$BATS_TEST_TMPDIR"
    printf 'file://%s/docs/gone.txt\n' "$BATS_TEST_TMPDIR"
    ;;
  delete)
    printf 'DELETE:%s\n' "\$*" >> "$BATS_TEST_TMPDIR/deleted.log"
    ;;
  *)
    printf 'nogon %s\n' "\$*"
    ;;
esac
EOF
  chmod +x "$STUB_DIR/nogon"
  export ZDOTS_SEARCH_BIN="$STUB_DIR/nogon"
  export ZDOTS_SEARCH_ENDPOINT="http://127.0.0.1:4433"
}

@test "zdots-search --help exits 0 with usage" {
  run "$BIN" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Usage: zdots-search"* ]]
}

@test "zdots-search routes bare query and search subcommand to nogon search" {
  run "$BIN" search "software craftsmanship"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nogon search --server-url http://127.0.0.1:4433"* ]]
  [[ "$output" == *"software craftsmanship"* ]]

  run "$BIN" "craftsmanship"
  [ "$status" -eq 0 ]
  [[ "$output" == *"nogon search --server-url http://127.0.0.1:4433"* ]]
}

@test "zdots-search prune --dry-run reports missing file:// entries without deleting" {
  run "$BIN" prune --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"[dry-run] missing: file://$BATS_TEST_TMPDIR/docs/gone.txt"* ]]
  [[ "$output" != *"keep.txt"* ]]
  [ ! -f "$BATS_TEST_TMPDIR/deleted.log" ]
}

@test "zdots-search prune deletes only missing file:// entries" {
  run "$BIN" prune
  [ "$status" -eq 0 ]
  [[ "$output" == *"pruned: file://$BATS_TEST_TMPDIR/docs/gone.txt"* ]]
  [[ "$output" == *"pruned 1/1 missing"* ]]
  grep -q "url:file://$BATS_TEST_TMPDIR/docs/gone.txt" "$BATS_TEST_TMPDIR/deleted.log"
  ! grep -q "keep.txt" "$BATS_TEST_TMPDIR/deleted.log"
}
