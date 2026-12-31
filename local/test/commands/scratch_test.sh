#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

test_scratch() {
  say "scratch makes a folder in the branch's own temp folder, and says so when it is run in no repo"
  local repo wt made home
  repo="$(new_repo)"
  expect_ok at "$repo" start feature
  wt="$repo/.worktrees/feature"
  home="$(home_of "$wt")"
  litter "${home%/*}"
  expect_ok at "$wt" scratch
  made="$(cat "$LAST_LOG")"
  [[ "$made" == "$home/kept/scratch."* ]] || die "scratch made its folder outside the branch's: $made"
  [ -d "$made" ] || die "scratch deleted the folder it printed"
  run_log at "$WORK" scratch
  assert_rc 1 "scratch in no repo"
  grep -q "not a git repository" "$LAST_LOG" || die "scratch did not say it was run in no repo"
}

run_tests test_scratch
