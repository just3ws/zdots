#!/usr/bin/env bats
# tests/phi_boundary.bats — PHI safety controls: scrubber, AI boundary, audit log, history hook

setup() {
  load "setup.bash"
  setup_environment
}

_log_show_phi_boundary() {
  /usr/bin/log show \
    --predicate 'subsystem == "com.zdots" AND category == "phi-boundary"' \
    --last 1m --info 2>/dev/null
}

_wait_for_unified_log_marker() {
  local marker="$1"
  local output=""
  for _ in 1 2 3 4 5; do
    output="$(_log_show_phi_boundary)"
    if [[ "$output" == *"$marker"* ]]; then
      printf "%s\n" "$output"
      return 0
    fi
    sleep 1
  done
  return 1
}

# ---------------------------------------------------------------------------
# PHI scrubber
# ---------------------------------------------------------------------------

@test "phi_scrubber: redacts SSN pattern" {
  run bash -c "printf '123-45-6789' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-SSN]"* ]]
  [[ "$output" != *"123-45-6789"* ]]
}

@test "phi_scrubber: redacts a labeled tax file number" {
  run bash -c "printf 'TFN 123 456 782 and tax file number: 87654321' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-TFN]"*"[REDACTED-TFN]"* ]]
  [[ "$output" != *"456 782"* && "$output" != *"87654321"* ]]
}

@test "phi_scrubber: redacts a BSB and a labeled account number, and leaves a bare number alone" {
  run bash -c "printf 'BSB 062-000 acct no. 12345678; build 20261209' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-BANK]"*"[REDACTED-BANK]"* ]]
  [[ "$output" != *"062-000"* && "$output" != *"12345678"* ]]
  [[ "$output" == *"build 20261209"* ]]
}

@test "phi_scrubber: redacts MRN label" {
  run bash -c "printf 'patient MRN: 00123456' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-MRN]"* ]]
  [[ "$output" != *"00123456"* ]]
}

@test "phi_scrubber: redacts DOB label" {
  run bash -c "printf 'DOB: 01/15/1980' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-DOB]"* ]]
  [[ "$output" != *"01/15/1980"* ]]
}

@test "phi_scrubber: connection string — fails hard (suppress-flagged)" {
  run bash -c "printf 'postgresql://user:secret@db.internal/mydb' | zdots-phi-scrub"
  [ "$status" -ne 0 ]
  [[ "$output" != *"secret"* ]]
}

@test "phi_scrubber: clean input passes through unchanged" {
  run bash -c "printf 'SELECT count(*) FROM users' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == "SELECT count(*) FROM users" ]]
}

@test "phi_scrubber (ruby adapter): UTF-8 survives a locale-less environment (Z-180)" {
  # launchd children get no locale env, so default_external is US-ASCII —
  # the adapter must retag capture2 output as UTF-8, not pass bytes through.
  # \u escapes keep the -e script ASCII-clean so it parses under LC_CTYPE=C.
  run env -u LANG -u LC_ALL LC_CTYPE=C "$REPO_ROOT/bin/zdots-ruby" -e '
    require "'"$REPO_ROOT"'/lib/zdots/ai/phi_scrubber"
    sample = "na\u00efve caf\u00e9 \u2014 \u2713 \u00fcber"
    out = Zdots::AI::PhiScrubber.call(sample)
    raise "wrong encoding: #{out.encoding}" unless out.encoding == Encoding::UTF_8
    raise "invalid encoding" unless out.valid_encoding?
    raise "content mangled: #{out.inspect}" unless out.include?("caf\u00e9")
    puts "ok"
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *ok* ]]
}

@test "phi_scrubber: redacts multiple patterns in one pass" {
  run bash -c "printf 'SSN 123-45-6789 MRN: 99 DOB: 01/01/2000' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-SSN]"* ]]
  [[ "$output" == *"[REDACTED-MRN]"* ]]
  [[ "$output" == *"[REDACTED-DOB]"* ]]
  [[ "$output" != *"123-45-6789"* ]]
}

@test "phi_scrubber: redacts cli_credentials --password flag" {
  run bash -c "printf 'psql --password secretval host' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED]"* ]]
  [[ "$output" != *"secretval"* ]]
}

@test "phi_scrubber: redacts cli_credentials -p flag" {
  run bash -c "printf 'mysql -p mypassword mydb' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED]"* ]]
  [[ "$output" != *"mypassword"* ]]
}

@test "phi_scrubber: redacts cli_credentials --api-key flag" {
  run bash -c "printf 'curl https://api.example.com --api-key token123abc' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED]"* ]]
  [[ "$output" != *"token123abc"* ]]
}

# ---------------------------------------------------------------------------
# AI boundary — zdots_ai_gate
# ---------------------------------------------------------------------------

@test "ai_boundary: ZDOTS_AI_MODE=none exits 2" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=none zdots_ai_gate test-tool"
  [ "$status" -eq 2 ]
  [[ "$output" == *"AI unavailable"* ]]
}

@test "ai_boundary: ZDOTS_AI_MODE=local does not exit" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=local zdots_ai_gate test-tool && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "ai_boundary: ZDOTS_AI_MODE=cloud does not exit" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=cloud zdots_ai_gate test-tool && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

# ---------------------------------------------------------------------------
# AI boundary — zdots_assert_local_endpoint
# ---------------------------------------------------------------------------

@test "ai_boundary: loopback 127.0.0.1 passes" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=local zdots_assert_local_endpoint http://127.0.0.1:11500 && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "ai_boundary: RFC-1918 10.x passes" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=local zdots_assert_local_endpoint http://10.0.1.50:11500 && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "ai_boundary: RFC-1918 192.168.x passes" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=local zdots_assert_local_endpoint http://192.168.1.100:11434 && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "ai_boundary: RFC-1918 172.16-31.x passes" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=local zdots_assert_local_endpoint http://172.20.0.1:11500 && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "ai_boundary: non-RFC-1918 endpoint exits 1 in local mode" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=local zdots_assert_local_endpoint http://api.openai.com"
  [ "$status" -eq 1 ]
  [[ "$output" == *"SECURITY"* ]]
}

@test "ai_boundary: cloud mode bypasses locality check" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=cloud zdots_assert_local_endpoint http://api.openai.com && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "ai_boundary: none mode bypasses locality check" {
  run bash -c "source $ZDOTDIR/lib/ai_boundary.bash && ZDOTS_AI_MODE=none zdots_assert_local_endpoint http://api.openai.com && echo ok"
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

# ---------------------------------------------------------------------------
# Audit log — zdots_audit_log
# ---------------------------------------------------------------------------

@test "audit_log: emits to Unified Logging without error (darwin)" {
  run bash -c "source $ZDOTDIR/lib/audit_log.bash && zdots_audit_log test_event detail=bats_run"
  [ "$status" -eq 0 ]
}

@test "audit_log: no-ops cleanly on non-darwin" {
  # Simulate non-darwin by overriding uname
  run bash -c "
    uname() { echo Linux; }
    export -f uname
    source $ZDOTDIR/lib/audit_log.bash
    zdots_audit_log test_event detail=linux_noop
    echo ok
  "
  [ "$status" -eq 0 ]
  [[ "$output" == *"ok"* ]]
}

@test "audit_log: boundary_violation event lands in log store" {
  local marker="bats_$$_$(date +%s)"
  run bash -c "source $ZDOTDIR/lib/audit_log.bash && zdots_audit_log boundary_violation test_marker=$marker"
  [ "$status" -eq 0 ]
  run _wait_for_unified_log_marker "$marker"
  if [ "$status" -ne 0 ]; then skip "Unified Logging not observable in this environment"; fi
  [[ "$output" == *"boundary_violation"* ]]
  [[ "$output" == *"$marker"* ]]
}

@test "audit_log: fault events appear as Fault type in log store" {
  local marker="fault_$$_$(date +%s)"
  bash -c "source $ZDOTDIR/lib/audit_log.bash && zdots_audit_log endpoint_assertion_fail test_marker=$marker"
  run _wait_for_unified_log_marker "$marker"
  if [ "$status" -ne 0 ]; then skip "Unified Logging not observable in this environment"; fi
  # Fault entries contain "Fault" in the log show output
  local fault_line
  fault_line=$(echo "$output" | grep "$marker")
  [[ "$fault_line" == *"Fault"* ]]
}

@test "audit_log: pass events appear as Info type in log store" {
  local marker="pass_$$_$(date +%s)"
  bash -c "source $ZDOTDIR/lib/audit_log.bash && zdots_audit_log endpoint_assertion_pass test_marker=$marker"
  run _wait_for_unified_log_marker "$marker"
  if [ "$status" -ne 0 ]; then skip "Unified Logging not observable in this environment"; fi
  local info_line
  info_line=$(echo "$output" | grep "$marker")
  [[ "$info_line" == *"Info"* ]]
}

# ---------------------------------------------------------------------------
# Shell hook metrics
# ---------------------------------------------------------------------------

@test "shell_hook_metrics: records slow hook overhead in SQLite" {
  local state_dir
  state_dir=$(mktemp -d)

  run zsh -c '
    XDG_STATE_HOME="'"$state_dir"'"
    ZDOTDIR="'"$ZDOTDIR"'"
    source "$ZDOTDIR/lib/shell_hook_metrics.bash"
    shell_hook_metrics_record "phi-history" "clean" 18 1 1700000000000
    result=""
    for _ in 1 2 3 4 5; do
      # -init /dev/null -batch: user .sqliterc modes must not decorate the
      # pipe-delimited row this test matches on.
      result=$(sqlite3 -init /dev/null -batch "$XDG_STATE_HOME/zdots/history.sqlite3" "SELECT hook, status, elapsed_ms, threshold_ms FROM shell_hook_metrics;" 2>/dev/null || true)
      [[ -n "$result" ]] && break
      sleep 0.2
    done
    printf "%s\n" "$result"
    rm -rf "$XDG_STATE_HOME"
  '

  [ "$status" -eq 0 ]
  [[ "$output" == *"phi-history|clean|18|1"* ]]
}

@test "shell_hook_metrics: hoists schema init once per DB and records asynchronously in Zsh" {
  local state_dir
  state_dir=$(mktemp -d)

  run zsh -c '
    XDG_STATE_HOME="'"$state_dir"'"
    ZDOTDIR="'"$ZDOTDIR"'"
    source "$ZDOTDIR/lib/shell_hook_metrics.bash"
    shell_hook_metrics_record "phi-history" "clean" 25 20 1700000000001
    [[ "$_SHM_INIT_DB" == "$XDG_STATE_HOME/zdots/history.sqlite3" ]] || exit 11
    shell_hook_metrics_record "phi-history" "clean" 30 20 1700000000002
    count=""
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      count=$(sqlite3 -init /dev/null -batch "$XDG_STATE_HOME/zdots/history.sqlite3" "SELECT count(*) FROM shell_hook_metrics;" 2>/dev/null || true)
      [[ "$count" == "2" ]] && break
      sleep 0.1
    done
    printf "count=%s\n" "$count"
    rm -rf "$XDG_STATE_HOME"
  '

  [ "$status" -eq 0 ]
  [[ "$output" == *"count=2"* ]]
}

# ---------------------------------------------------------------------------
# PHI history hook
# ---------------------------------------------------------------------------

@test "phi_history: SSN is redacted in history" {
  run zsh -c '
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    ZDOTS_HISTORY_REDACT=1
    HISTFILE=$(mktemp)
    zshaddhistory "cmd with 123-45-6789 in it"
    fc -l 1 2>/dev/null
    rm -f "$HISTFILE"
  '
  [[ "$output" == *"[REDACTED-SSN]"* ]]
  [[ "$output" != *"123-45-6789"* ]]
}

@test "phi_history: connection string is suppressed entirely" {
  run zsh -c '
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    ZDOTS_HISTORY_REDACT=1
    HISTFILE=$(mktemp)
    result=$(zshaddhistory "psql postgresql://user:pass@host/db"; echo $?)
    # hook returns 1 (suppress) for connection strings
    echo "return:$result"
    rm -f "$HISTFILE"
  '
  [[ "$output" == *"return:1"* ]]
}

@test "phi_history: clean command is allowed through" {
  run zsh -c '
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    ZDOTS_HISTORY_REDACT=1
    zshaddhistory "git status"
    echo "return:$?"
  '
  [[ "$output" == *"return:0"* ]]
}

@test "phi_history: hook skipped when ZDOTS_HISTORY_REDACT=0" {
  run zsh -c '
    ZDOTS_HISTORY_REDACT=0
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    # If skipped, zshaddhistory function should not exist
    typeset -f zshaddhistory > /dev/null 2>&1 && echo "defined" || echo "skipped"
  '
  [[ "$output" == *"skipped"* ]]
}

@test "phi_history: startup check enforces initialization — missing patterns file fails shell startup" {
  run zsh -c '
    ZDOTDIR="$BATS_TEST_TMPDIR"
    mkdir -p "$BATS_TEST_TMPDIR/lib" "$BATS_TEST_TMPDIR/conf.d"
    # Copy lib but omit etc/phi-patterns.yaml (will cause init failure)
    cp '"$ZDOTDIR"'/lib/phi_scrubber.bash "$BATS_TEST_TMPDIR/lib/"
    cp '"$ZDOTDIR"'/lib/audit_log.bash "$BATS_TEST_TMPDIR/lib/" 2>/dev/null || true
    cp '"$ZDOTDIR"'/lib/shell_hook_metrics.bash "$BATS_TEST_TMPDIR/lib/" 2>/dev/null || true
    cp '"$ZDOTDIR"'/conf.d/55-phi-history.zsh "$BATS_TEST_TMPDIR/conf.d/"

    # Try to source the history config (will fail because patterns file is missing)
    source "$BATS_TEST_TMPDIR/conf.d/55-phi-history.zsh" 2>&1
  '
  [ "$status" -ne 0 ]
  [[ "$output" == *"FATAL"* ]]
  [[ "$output" == *"PHI pattern compilation failed"* ]]
  [[ "$output" == *"History redaction unavailable"* ]]
}

@test "phi_history: suppressed command emits audit event" {
  run zsh -c '
    ZDOTDIR="'"$ZDOTDIR"'"
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    # Stub audit_log after sourcing (55-phi-history sources audit_log.bash which defines it)
    _audit_tmp=$(mktemp)
    zdots_audit_log() { printf "%s\n" "$1" >> "$_audit_tmp"; }
    ZDOTS_HISTORY_REDACT=1
    zshaddhistory "psql postgresql://user:pass@host/db"
    cat "$_audit_tmp"; rm -f "$_audit_tmp"
  '
  [[ "$output" == *"history_suppressed"* ]]
}

@test "phi_history: redacted command emits audit event" {
  run zsh -c '
    ZDOTDIR="'"$ZDOTDIR"'"
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    _audit_tmp=$(mktemp)
    zdots_audit_log() { printf "%s\n" "$1" >> "$_audit_tmp"; }
    ZDOTS_HISTORY_REDACT=1
    HISTFILE=$(mktemp)
    zshaddhistory "cmd with SSN 123-45-6789 here"
    cat "$_audit_tmp"; rm -f "$_audit_tmp"
  '
  [[ "$output" == *"history_redacted"* ]]
}

@test "phi_history: resident scrubber cold start does not print the overhead warning" {
  run zsh -c '
    zmodload zsh/datetime
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    shell_hook_metrics_record() { :; }
    # Make the (re)start of the resident scrubber slower than the print threshold.
    functions -c _phi_srv_start _phi_srv_start_real
    _phi_srv_start() { sleep 0.05; _phi_srv_start_real; }
    _phi_srv_stop   # as after an idle exit: the next command restarts it
    zshaddhistory "git status" 2>&1
    echo "return:$?"
    _phi_srv_stop
  '
  [[ "$output" == *"return:0"* ]]
  [[ "$output" != *"overhead"* ]]
}

@test "phi_history: slow call on a warm resident scrubber still warns" {
  run zsh -c '
    zmodload zsh/datetime
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    shell_hook_metrics_record() { :; }
    zshaddhistory "git status" 2>/dev/null   # warm the resident scrubber
    functions -c _phi_srv_scrub _phi_srv_scrub_real
    _phi_srv_scrub() { sleep 0.05; _phi_srv_scrub_real "$@"; }
    zshaddhistory "git status" 2>&1
    _phi_srv_stop
  '
  [[ "$output" == *"phi-history:"*"overhead"* ]]
}

@test "phi_history: resident scrubber starts with the shell, so the first command is warm" {
  run zsh -c '
    zmodload zsh/datetime
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    shell_hook_metrics_record() { :; }
    [[ -n "$_phi_srv_pid" ]] && kill -0 "$_phi_srv_pid" && echo "started"
    zshaddhistory "git status" 2>&1
    echo "cold:$_phi_srv_cold"
    _phi_srv_stop
  '
  [[ "$output" == *"started"* ]]
  [[ "$output" == *"cold:0"* ]]
}

@test "phi_history: resident scrubber idles out after 8h unless overridden" {
  run zsh -c '
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    ps -E -o command= -p "$_phi_srv_pid" | tr " " "\n" | grep "^ZDOTS_PHI_SERVE_IDLE="
    _phi_srv_stop
  '
  [[ "$output" == *"ZDOTS_PHI_SERVE_IDLE=28800"* ]]
}

# ---------------------------------------------------------------------------
# ZDOTS_LAST_COMMAND truncation
# ---------------------------------------------------------------------------

@test "observability: ZDOTS_LAST_COMMAND capped at 512 bytes" {
  # zdots_trace_init guard in 05-observability.zsh requires the function to exist
  # before the file is sourced; stub it and zdots_trace_log to avoid real tracing.
  run zsh -c '
    PATH="/usr/bin:/bin"
    autoload -Uz add-zsh-hook
    function zdots_trace_init { :; }
    function zdots_trace_log  { :; }
    source '"$ZDOTDIR"'/conf.d/05-observability.zsh
    long=$(printf "%0.s-" {1..600})
    _zdots_trace_preexec "$long"
    printf "%d\n" "${#ZDOTS_LAST_COMMAND}"
  '
  [ "$status" -eq 0 ]
  [ "$output" -le 512 ]
}

# ---------------------------------------------------------------------------
# PHI Pattern Registry — etc/phi-patterns.yaml + lib/phi_scrubber.bash
# ---------------------------------------------------------------------------

@test "phi_registry: binary available — zdots-phi-scrub in PATH" {
  run command -v zdots-phi-scrub
  [ "$status" -eq 0 ]
}

@test "phi_registry: init validation — zdots-phi-scrub --init succeeds" {
  run zdots-phi-scrub --init
  [ "$status" -eq 0 ]
  [[ "$output" == *"pattern"* ]]
}

@test "phi_registry: patterns file validation — missing patterns fails" {
  run bash -c "
    ZDOTDIR='$BATS_TEST_TMPDIR' \
    zdots-phi-scrub --init 2>&1
  "
  [ "$status" -ne 0 ]
  [[ "$output" == *"not found"* ]]
}

@test "phi_registry: compiles SSN pattern from YAML" {
  run bash -c "printf '123-45-6789' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-SSN]"* ]]
  [[ "$output" != *"123-45-6789"* ]]
}

@test "phi_registry: compiles MRN pattern from YAML" {
  run bash -c "printf 'MRN: 00123456' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-MRN]"* ]]
}

@test "phi_registry: compiles DOB pattern from YAML" {
  run bash -c "printf 'DOB: 01/15/1980' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-DOB]"* ]]
}

@test "phi_registry: conn_string is suppress-flagged — binary fails hard" {
  run bash -c "printf 'postgresql://user:secret@db.internal/mydb' | zdots-phi-scrub"
  [ "$status" -ne 0 ]
  [[ "$output" != *"secret"* ]]
}

@test "phi_registry: --check flag: true for conn_string" {
  run bash -c "printf 'postgresql://user:pass@host/db' | zdots-phi-scrub --check"
  [ "$status" -eq 0 ]
}

@test "phi_registry: --check flag: false for SSN (redact, not suppress)" {
  run bash -c "printf '123-45-6789' | zdots-phi-scrub --check"
  [ "$status" -ne 0 ]
}

@test "phi_registry: --check flag: false for clean input" {
  run bash -c "printf 'git status' | zdots-phi-scrub --check"
  [ "$status" -ne 0 ]
}

@test "phi_registry: --check flag: true for mysql conn string" {
  run bash -c "printf 'mysql://user:pass@host/db' | zdots-phi-scrub --check"
  [ "$status" -eq 0 ]
}

@test "phi_registry: --check flag: true for redis conn string" {
  run bash -c "printf 'redis://user:pass@host:6379/0' | zdots-phi-scrub --check"
  [ "$status" -eq 0 ]
}

@test "phi_registry: inline_credentials pattern redacted" {
  run bash -c "printf 'export api_key=abc123secret' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED]"* ]]
  [[ "$output" != *"abc123secret"* ]]
}

@test "phi_registry: three redact patterns active in one pass" {
  run bash -c "printf 'SSN 123-45-6789 MRN: 99 DOB: 01/01/2000' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-SSN]"* ]]
  [[ "$output" == *"[REDACTED-MRN]"* ]]
  [[ "$output" == *"[REDACTED-DOB]"* ]]
}

@test "phi_registry: cross-layer — history hook uses registry suppress pattern" {
  run zsh -c '
    ZDOTDIR="'"$ZDOTDIR"'"
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    ZDOTS_HISTORY_REDACT=1
    zshaddhistory "psql postgresql://user:pass@host/db"
    echo "return:$?"
  '
  [[ "$output" == *"return:1"* ]]
}

@test "phi_registry: cross-layer — history hook uses registry credential pattern" {
  run zsh -c '
    ZDOTDIR="'"$ZDOTDIR"'"
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    ZDOTS_HISTORY_REDACT=1
    HISTFILE=$(mktemp)
    zshaddhistory "curl https://api.example.com --token abc123"
    fc -l 1 2>/dev/null
    rm -f "$HISTFILE"
  '
  [[ "$output" == *"[REDACTED]"* ]]
  [[ "$output" != *"abc123"* ]]
}

@test "phi_registry: cross-layer — history hook redacts cli_credentials" {
  run zsh -c '
    ZDOTDIR="'"$ZDOTDIR"'"
    source '"$ZDOTDIR"'/conf.d/55-phi-history.zsh
    ZDOTS_HISTORY_REDACT=1
    HISTFILE=$(mktemp)
    zshaddhistory "psql --password secretval mydb"
    fc -l 1 2>/dev/null
    rm -f "$HISTFILE"
  '
  [[ "$output" == *"[REDACTED]"* ]]
  [[ "$output" != *"secretval"* ]]
}

# ---------------------------------------------------------------------------
# Message Hygiene Pipeline
# ---------------------------------------------------------------------------

@test "message_hygiene: clean input passes through" {
  run bash -c "ZDOTDIR='$ZDOTDIR' source $ZDOTDIR/lib/message_hygiene.bash && printf 'SELECT count(*) FROM users' | zdots_message_hygiene"
  [ "$status" -eq 0 ]
  [[ "$output" == "SELECT count(*) FROM users" ]]
}

@test "message_hygiene: redacts SSN in pipeline" {
  run bash -c "ZDOTDIR='$ZDOTDIR' source $ZDOTDIR/lib/message_hygiene.bash && printf 'patient SSN 123-45-6789 admitted' | zdots_message_hygiene"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-SSN]"* ]]
  [[ "$output" != *"123-45-6789"* ]]
}

@test "message_hygiene: fails hard on conn_string" {
  run bash -c "ZDOTDIR='$ZDOTDIR' source $ZDOTDIR/lib/message_hygiene.bash && printf 'postgresql://user:secret@db.internal/mydb' | zdots_message_hygiene 2>&1; printf 'exit:%d\n' \$?"
  # Suppress-flagged input exits 2 (stack-wide suppress code: binary → hygiene → history hook).
  [[ "$output" == *"exit:2"* ]]
  [[ "$output" != *"secret"* ]]
}

@test "message_hygiene: strips ANSI escapes before PHI matching" {
  # Normalization runs before phi_scrub — ANSI-wrapped credentials must still be redacted.
  run bash -c "ZDOTDIR='$ZDOTDIR' source $ZDOTDIR/lib/message_hygiene.bash && printf 'token=\033[1mabc123\033[0m' | zdots_message_hygiene"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED]"* ]]
  [[ "$output" != *"abc123"* ]]
}

# ---------------------------------------------------------------------------
# Resident scrubber (Z-283)
# ---------------------------------------------------------------------------

@test "phi-history: resident scrubber round-trips, survives death, honors kill switch" {
  run zsh -ic '
    zshaddhistory "echo resident-one" || exit 10
    p1=$_phi_srv_pid
    zshaddhistory "echo resident-two" || exit 11
    [[ -n "$p1" && "$p1" == "$_phi_srv_pid" ]] || exit 12   # one process, reused
    zshaddhistory "postgresql://u:s@db.internal/x" && exit 13 # suppress via resident
    kill "$_phi_srv_pid" 2>/dev/null; sleep 0.1
    zshaddhistory "echo after-death" || exit 14              # fallback + respawn
    line="deploy --token sekret123"
    zshaddhistory "$line" >/dev/null 2>&1
    oneshot="$(print -r -- "$line" | zdots-phi-scrub 2>/dev/null)"
    [[ "$_phi_srv_payload" == "$oneshot" ]] || exit 15       # byte parity
    ZDOTS_PHI_COPROC=0
    _phi_srv_stop
    zshaddhistory "echo disabled" || exit 16
    [[ -z "$_phi_srv_pid" ]] || exit 17                      # kill switch: no server
    echo RESIDENT-OK
  '
  [ "$status" -eq 0 ]
  [[ "$output" == *"RESIDENT-OK"* ]]
}

# A connection string blocks only when it carries a password; the password-free
# user@host form (e.g. a documented default URL) is redacted and passes.
@test "phi_registry: password-free conn string is redacted, not suppressed" {
  run bash -c "printf 'postgresql://zdots_rw@/my' | zdots-phi-scrub --check"
  [ "$status" -ne 0 ]
  run bash -c "printf 'default: postgresql://zdots_rw@/my' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-CONN]"* ]]
  [[ "$output" != *"zdots_rw"* ]]
}

@test "phi_registry: conn string with an empty user but a password still fails hard" {
  run bash -c "printf 'redis://:s3cret@127.0.0.1:6379/0' | zdots-phi-scrub"
  [ "$status" -ne 0 ]
  [[ "$output" != *"s3cret"* ]]
}

@test "phi_registry: user@host:port without a password is redacted, not suppressed" {
  run bash -c "printf 'postgresql://app@db.internal:5432/prod' | zdots-phi-scrub"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[REDACTED-CONN]"* ]]
  [[ "$output" != *"db.internal"* ]]
}
