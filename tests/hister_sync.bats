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
  local formula="$1"
  local dir="$FAKE_PREFIX/opt/$formula/bin"
  mkdir -p "$dir"
  printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*"\n' "$formula" > "$dir/$formula"
  chmod +x "$dir/$formula"
}

@test "hister-sync: finds the engine under its new formula name, nogon" {
  install_engine nogon
  run "$BIN/hister-sync" search craftsmanship
  [ "$status" -eq 0 ]
  [[ "$output" == "nogon search --server-url "*" craftsmanship" ]]
}

@test "hister-sync: still finds the engine under the old formula name, hister" {
  install_engine hister
  run "$BIN/hister-sync" search craftsmanship
  [ "$status" -eq 0 ]
  [[ "$output" == "hister search --server-url "*" craftsmanship" ]]
}

@test "hister-sync: names both formulas when neither is installed" {
  run "$BIN/hister-sync" search craftsmanship
  [ "$status" -eq 1 ]
  [[ "$output" == *"nogon"* ]]
  [[ "$output" == *"brew install nogon"* ]]
}
