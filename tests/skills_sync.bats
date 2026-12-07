#!/usr/bin/env bats
# tests/skills_sync.bats — zdots-skills-sync carries skills where agents can read them.
#
# Codex and other agents read .agents/skills; Claude Code reads .claude/skills. A skill that
# exists only under .agents/skills is invisible to Claude (panoramic-view, found 2026-12-07).
# Scoped skills, like panoramic-view, go only to the repos they serve.

setup() {
  load "setup.bash"
  setup_environment
  SYNC="$REPO_ROOT/bin/zdots-skills-sync"
  TMP="$(mktemp -d)"
  # A fixture zdots: the real canonical skills, so the lists in the script resolve.
  export ZDOTDIR="$TMP/zdots"
  mkdir -p "$ZDOTDIR/.agents"
  cp -R "$REPO_ROOT/.agents/skills" "$ZDOTDIR/.agents/skills"
  APP="$TMP/some-app"
  EVIDENCE="$TMP/media-pipeline"
  mkdir -p "$APP" "$EVIDENCE"
}

teardown() {
  rm -rf "$TMP"
}

@test "sync links every .agents skill into .claude/skills with a relative link" {
  run "$SYNC" "$APP"
  [ "$status" -eq 0 ]
  [ -L "$APP/.claude/skills/tdd" ]
  [ "$(readlink "$APP/.claude/skills/tdd")" = "../../.agents/skills/tdd" ]
  [ -f "$APP/.claude/skills/tdd/SKILL.md" ]
}

@test "a repo's own .agents skill is linked for Claude too" {
  mkdir -p "$APP/.agents/skills/local-only"
  printf -- '---\nname: local-only\n---\n' >"$APP/.agents/skills/local-only/SKILL.md"
  run "$SYNC" "$APP"
  [ "$status" -eq 0 ]
  [ -L "$APP/.claude/skills/local-only" ]
}

@test "--check counts a missing Claude link as drift, and passes after a sync" {
  "$SYNC" "$APP"
  rm "$APP/.claude/skills/tdd"
  run "$SYNC" --check "$APP"
  [ "$status" -eq 1 ]
  [[ "$output" == *"drift=1"* ]]
  "$SYNC" "$APP"
  run "$SYNC" --check "$APP"
  [ "$status" -eq 0 ]
}

@test "a real folder in .claude/skills is never replaced, and --check reports it" {
  mkdir -p "$APP/.claude/skills/tdd"
  printf 'mine\n' >"$APP/.claude/skills/tdd/SKILL.md"
  run "$SYNC" "$APP"
  [ "$(cat "$APP/.claude/skills/tdd/SKILL.md")" = "mine" ]
  [[ "$output" == *"conflict"*"tdd"* ]]
  run "$SYNC" --check "$APP"
  [ "$status" -eq 1 ]
}

@test "panoramic-view goes to the repos that produce Panoramic evidence, and no others" {
  run "$SYNC" "$APP" "$EVIDENCE"
  [ "$status" -eq 0 ]
  [ -f "$EVIDENCE/.agents/skills/panoramic-view/SKILL.md" ]
  [ -L "$EVIDENCE/.claude/skills/panoramic-view" ]
  [ ! -e "$APP/.agents/skills/panoramic-view" ]
}

@test "zdots itself gets Claude links without copying onto itself" {
  run "$SYNC" "$ZDOTDIR"
  [ "$status" -eq 0 ]
  [ -L "$ZDOTDIR/.claude/skills/panoramic-view" ]
  [ -f "$ZDOTDIR/.claude/skills/panoramic-view/SKILL.md" ]
  run "$SYNC" --check "$ZDOTDIR"
  [ "$status" -eq 0 ]
}
