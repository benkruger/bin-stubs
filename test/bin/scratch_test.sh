#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"

test_scratch() {
  say "bin/scratch makes a folder in the branch's own temp folder, and bin/cleanup deletes it"
  local repo wt made
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "bin"
  expect_ok "$repo/bin/start" feature
  wt="$repo/.worktrees/feature"
  litter "$(dirname "$(tmp_home "$repo")")"
  expect_ok alone "$wt/bin/scratch"
  made="$(cat "${LAST_LOG}")"
  [[ "$made" == "$(tmp_home "$wt")/kept/scratch."* ]] || die "bin/scratch made its folder outside the branch's: $made"
  [ -d "$made" ] || die "bin/scratch deleted the folder it printed"
  printf 'feature\n' >"$wt/feature.txt"
  git -C "$wt" add -A
  git -C "$wt" commit -q -m "feature"
  git -C "$repo" merge -q --ff-only feature
  expect_ok "$repo/bin/cleanup" feature
  [ ! -e "$made" ] || die "bin/cleanup left the folder bin/scratch made"
}

run_tests test_scratch
