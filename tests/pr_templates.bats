#!/usr/bin/env bats
# tests/pr_templates.bats — the PSGOI and PR shapes, and their verbatim copies in vdots and adots

setup() {
  load "setup.bash"
  setup_environment
  PR_TEMPLATE=".github/PULL_REQUEST_TEMPLATE.md"
  PSGOI_TEMPLATE=".github/ISSUE_TEMPLATE/psgoi.md"
}

headings() {
  grep -E '^## ' "$1"
}

@test "the PR template has its sections in order" {
  run headings "$REPO_ROOT/$PR_TEMPLATE"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' '## Problem' '## Change' '## Scope and Risk' '## Checks' '## After Pull' '## Related')" ]
}

@test "the PSGOI template has its sections in order" {
  run headings "$REPO_ROOT/$PSGOI_TEMPLATE"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' '## Problem' '## Symptoms' '## Goals' '## Objectives' '## Interventions' '## Sources')" ]
}

@test "the guide names both templates" {
  run grep -c -e "$PR_TEMPLATE" -e "$PSGOI_TEMPLATE" "$REPO_ROOT/docs/psgoi-and-pull-requests.md"
  [ "$status" -eq 0 ]
  [ "$output" -ge 2 ]
}

# A sibling checkout that has no copy yet (not on the machine, or not pulled) skips;
# a copy that exists must match, so drift fails but pull order never does.
same_as_source() {
  local root="$1" name="$2" rel
  for rel in "$PR_TEMPLATE" "$PSGOI_TEMPLATE"; do
    [ -f "$root/$rel" ] || skip "$name has no $rel on this machine yet"
    cmp "$REPO_ROOT/$rel" "$root/$rel"
  done
}

@test "vdots carries verbatim copies" {
  same_as_source "${ZDOTS_VDOTS_DIR:-$HOME/.config/nvim}" vdots
}

@test "adots carries verbatim copies" {
  same_as_source "$HOME" adots
}
