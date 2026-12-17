#!/usr/bin/env bats
# tests/zdots_platform.bats — zdots-platform against three throwaway repos in a fake HOME.
# The platform works on main, with a branch per PR; nothing names a `work` branch, and main is never pushed.

setup() {
  load "setup"
  setup_environment
  CMD="$REPO_ROOT/bin/zdots-platform"
  export HOME="$BATS_TEST_TMPDIR/home" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com
  ORIG="$BATS_TEST_TMPDIR/origins"
  mkdir -p "$HOME/.config" "$ORIG"
  for r in zdots vdots adots; do
    git init -q -b main "$ORIG/$r.seed"
    git -C "$ORIG/$r.seed" commit -q --allow-empty -m "$r 1"
    git clone -q --bare "$ORIG/$r.seed" "$ORIG/$r.git"
  done
  git clone -q "$ORIG/zdots.git" "$HOME/.config/zsh"
  git clone -q "$ORIG/vdots.git" "$HOME/.config/nvim"
  git clone -q --bare "$ORIG/adots.git" "$HOME/.homegit"
  git --git-dir="$HOME/.homegit" config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
  git --git-dir="$HOME/.homegit" fetch -q origin
  mkdir -p "$HOME/.config/zsh/backlog/tasks"
}

# A new commit on origin's main for one repo.
upstream() { git -C "$ORIG/$1.seed" commit -q --allow-empty -m "$1 up" && git -C "$ORIG/$1.seed" push -q "$ORIG/$1.git" main; }

@test "verify compares each repo's main with origin/main; no work branch anywhere" {
  run "$CMD" verify
  [ "$status" -eq 0 ]
  [[ "$output" == *"zdots: main MATCH origin/main"* ]]
  [[ "$output" != *work* ]]
  upstream vdots
  git -C "$HOME/.config/nvim" fetch -q origin
  run "$CMD" verify
  [ "$status" -eq 1 ]
  [[ "$output" == *"vdots: main BEHIND origin/main by 1"* ]]
}

@test "push names the current branch with an explicit refspec and never pushes main" {
  run "$CMD" push
  [ "$status" -eq 0 ] && [ -z "$output" ]
  git -C "$HOME/.config/zsh" switch -q -c fix/x
  git -C "$HOME/.config/zsh" commit -q --allow-empty -m change
  run "$CMD" push
  [[ "$output" == *'git -C ~/.config/zsh push origin "refs/heads/fix/x:refs/heads/fix/x"'* ]]
  [[ "$output" != *main* ]]
  run "$CMD" push --run
  [ "$status" -eq 0 ]
  git --git-dir="$ORIG/zdots.git" rev-parse -q --verify refs/heads/fix/x
  git -C "$HOME/.config/nvim" commit -q --allow-empty -m "on main"
  run "$CMD" push --run
  [[ "$output" == *"vdots: on main; main is never pushed from here"* ]]
  [ "$(git --git-dir="$ORIG/vdots.git" rev-list --count main)" = 1 ]
}

@test "integrate fast-forwards main, on main or beside a branch, and leaves the branch alone" {
  upstream zdots; upstream vdots
  git -C "$HOME/.config/nvim" switch -q -c fix/y
  run "$CMD" integrate
  [ "$status" -eq 0 ]
  [[ "$output" == *"zdots  fast-forwarded 1 commit(s)"* ]]
  [[ "$output" == *"vdots  main fast-forwarded 1 commit(s); fix/y left as it is"* ]]
  [ "$(git -C "$HOME/.config/zsh" rev-parse HEAD)" = "$(git --git-dir="$ORIG/zdots.git" rev-parse main)" ]
  [ "$(git -C "$HOME/.config/nvim" rev-parse main)" = "$(git --git-dir="$ORIG/vdots.git" rev-parse main)" ]
  [ "$(git -C "$HOME/.config/nvim" branch --show-current)" = fix/y ]
}
