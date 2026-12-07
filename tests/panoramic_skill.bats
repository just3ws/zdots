#!/usr/bin/env bats
# tests/panoramic_skill.bats — the panoramic-view skill is the one source, and it says when it can't run

setup() {
  load "setup.bash"
  setup_environment
  SKILL="$REPO_ROOT/.agents/skills/panoramic-view/SKILL.md"
  AGENTS="$REPO_ROOT/AGENTS.md"
}

_agents_section() {
  awk '/^## Panoramic View/{on=1; next} on && /^(## |<!--)/{exit} on' "$AGENTS"
}

@test "panoramic: AGENTS.md section is a pointer to the skill, not a second copy" {
  section="$(_agents_section)"
  grep -q '\.agents/skills/panoramic-view/SKILL.md' <<<"$section"
  [ "$(grep -c '[^[:space:]]' <<<"$section")" -le 3 ]
}

@test "panoramic: the skill says to stop when mp isn't on this machine" {
  grep -q 'command -v mp' "$SKILL"
  grep -qi 'stop' "$SKILL"
}

@test "panoramic: the skill keeps the activation lessons" {
  grep -qi 'fail closed' "$SKILL"
  grep -qi 'never retry' "$SKILL"
  grep -qi 'operational run count' "$SKILL"
}

@test "panoramic: the skill keeps the worker-status warning" {
  grep -q 'zdots-ctx worker status' "$SKILL"
}
