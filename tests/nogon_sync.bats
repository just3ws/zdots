#!/usr/bin/env bats

setup() {
  load "setup.bash"
  setup_environment
  BIN="$REPO_ROOT/bin"
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"

  FAKE_PREFIX="$BATS_TEST_TMPDIR/brew"
  STUB_DIR="$BATS_TEST_TMPDIR/stub-bin"
  mkdir -p "$STUB_DIR"

  printf '#!/usr/bin/env bash\n[[ "$1" == --prefix ]] && printf "%%s\\n" "%s"\n' "$FAKE_PREFIX" > "$STUB_DIR/brew"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUB_DIR/curl"
  chmod +x "$STUB_DIR/brew" "$STUB_DIR/curl"
  export PATH="$STUB_DIR:$PATH"
}

install_engine() {
  local dir="$FAKE_PREFIX/opt/nogon/bin"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\nprintf "nogon %%s\\n" "$*"\n' > "$dir/nogon"
  chmod +x "$dir/nogon"
}

@test "nogon-sync: runs the engine from Homebrew's nogon formula" {
  install_engine
  run "$BIN/nogon-sync" search craftsmanship
  [ "$status" -eq 0 ]
  [[ "$output" == "nogon search --server-url "*" craftsmanship" ]]
}

@test "nogon-sync: says how to install the engine when it's missing" {
  run "$BIN/nogon-sync" search craftsmanship
  [ "$status" -eq 1 ]
  [[ "$output" == *"brew install nogon"* ]]
}
