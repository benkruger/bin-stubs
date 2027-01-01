#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

in_branch() { at "$1" with_lib branch "${@:2}"; }

test_check_branch() {
  say "a branch name git or a folder cannot hold is refused"
  expect_ok in_branch "$WORK" check_branch feature
  run_log in_branch "$WORK" check_branch a/b
  assert_rc 1 "a branch name with a slash"
  run_log in_branch "$WORK" check_branch bad..name
  assert_eq "$(cat "$LAST_LOG")" "${0##*/}: unsafe branch name: 'bad..name'" "what the refusal says"
}

test_enter_main() {
  say "a command goes to the main checkout from anywhere in the repo"
  local repo
  repo="$(empty_repo)"
  git -C "$repo" commit -q --allow-empty -m init
  git -C "$repo" worktree add -q -b feature "$WORK/feature"
  assert_eq "$(in_branch "$WORK/feature" eval 'enter_main; pwd')" "$repo" "the folder a command in a worktree goes to"
  run_log in_branch "$WORK" enter_main
  assert_rc 1 "a command outside a repo"
}

test_refuse_locked() {
  say "the folder packages update in locks main for every branch but its own"
  expect_ok in_branch "$WORK" refuse_locked feature
  mkdir -p "$WORK/.worktrees/dependencies"
  expect_ok in_branch "$WORK" refuse_locked dependencies
  run_log in_branch "$WORK" refuse_locked feature
  assert_rc 1 "a branch while main is locked"
  grep -q "main is locked while its packages update in .worktrees/dependencies" "$LAST_LOG" || die "the refusal did not name the lock"
}

test_pull_upstream() {
  say "a pull takes what the upstream has and stops the script when it cannot"
  local repo behind="$WORK/behind"
  repo="$(empty_repo)"
  git -C "$repo" commit -q --allow-empty -m init
  run_log in_branch "$repo" pull_upstream
  assert_rc 1 "a branch with no upstream"
  git clone -q "$repo" "$behind"
  git -C "$repo" commit -q --allow-empty -m more
  expect_ok in_branch "$behind" pull_upstream
  assert_eq "$(git -C "$behind" rev-parse HEAD)" "$(git -C "$repo" rev-parse HEAD)" "the commit pulled"
  mv "$repo" "$repo-gone"
  run_log in_branch "$behind" eval 'pull_upstream || true; echo went on'
  [ "$LAST_RC" -ne 0 ] || die "a pull that failed did not stop the script"
}

run_tests test_check_branch test_enter_main test_refuse_locked test_pull_upstream
