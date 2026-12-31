#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

test_finish() {
  say "finish lands a branch from inside its worktree and deletes it, and leaves another alone"
  local repo wt base
  repo="$(new_repo)"
  with_origin "$repo"
  wt="$repo/.worktrees/feature"
  run_log at "$repo" finish
  assert_rc 2 "finish with no arguments"
  expect_ok at "$repo" start other
  expect_ok at "$repo" start feature
  run_log at "$repo" finish feature <<<"$(message "Land nothing.")"
  assert_rc 1 "a branch with nothing new"
  [ -d "$wt" ] || die "finish cleaned up a branch that did not land"
  printf '\nFeature.\n' >>"$wt/notes.md"
  save "$wt" feature
  base="$(git -C "$repo" rev-parse HEAD)"
  expect_ok at "$wt" finish feature <<<"$(message "Land the feature.")"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$repo-origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
  [ ! -e "$wt" ] || die "finish left the worktree"
  ! git -C "$repo" rev-parse -q --verify refs/heads/feature >/dev/null || die "finish left the branch"
  [ -d "$repo/.worktrees/other" ] || die "finish removed another branch's worktree"
}

run_tests test_finish
