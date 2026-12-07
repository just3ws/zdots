#!/usr/bin/env bats
# tests/principles.bats — the operating principles stay written down and linked from AGENTS.md

setup() {
  load "setup.bash"
  setup_environment
  PRINCIPLES="$REPO_ROOT/docs/principles"
  AGENTS="$REPO_ROOT/AGENTS.md"
}

@test "principles: Snake in a Can has its own page" {
  [ -s "$PRINCIPLES/snake-in-a-can.md" ]
  grep -q '^# Snake in a Can' "$PRINCIPLES/snake-in-a-can.md"
}

@test "principles: AGENTS.md links every principle page" {
  for page in "$PRINCIPLES"/*.md; do
    name="${page##*/}"
    grep -q "docs/principles/${name}" "$AGENTS" || {
      echo "AGENTS.md doesn't link docs/principles/${name}"
      return 1
    }
  done
}

@test "principles: every principle link in AGENTS.md resolves" {
  grep -oE 'docs/principles/[A-Za-z0-9._-]+\.md' "$AGENTS" | sort -u | while read -r link; do
    [ -s "$REPO_ROOT/$link" ] || {
      echo "AGENTS.md links missing page $link"
      return 1
    }
  done
}

@test "principles: AGENTS.md keeps the order Snake, Schrute, Cook Ding, Blink" {
  tr '\n' ' ' <"$AGENTS" | grep -qE 'Order of the principles: Snake in a Can.*Schrute Test.*Cook Ding.*Blink Test'
}

@test "principles: AGENTS.md says to stop when the way back is unclear" {
  grep -qi 'way back is unclear' "$AGENTS"
}
