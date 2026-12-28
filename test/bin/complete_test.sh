#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"

test_complete() {
  say "bin/complete lands a branch and deletes it"
  local repo origin wt base others
  repo="$(new_repo)"
  keep "$repo"
  origin="$WORK/complete-origin.git"
  prime_repo "$repo" shell
  printf '# Notes\n' >"$repo/notes.md"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m primed
  git init -q --bare "$origin"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" push -q -u origin main
  git -C "$repo" config core.hooksPath .githooks

  run_log "$repo/bin/complete"
  assert_rc 2 "bin/complete with no arguments"
  expect_ok "$repo/bin/start" other
  printf '# Other\n' >"$repo/.worktrees/other/other.md"
  expect_ok "$repo/.worktrees/other/bin/commit" --no-push other <<<"$(message "Add another branch.")"
  git -C "$repo" merge -q --ff-only other
  git -C "$repo" push -q origin main
  others="$(dirname "$(tmp_home "$repo")")/other/kept"
  mkdir -p "$others"
  litter "${others%/*/*}"
  expect_ok "$repo/bin/start" feature
  wt="$repo/.worktrees/feature"
  run_log "$repo/bin/complete" feature <<<'Land nothing'
  assert_rc 1 "a branch with nothing new"
  [ -d "$wt" ] || die "bin/complete cleaned up a branch that did not land"
  printf '\nFeature.\n' >>"$wt/notes.md"
  expect_ok "$wt/bin/commit" --no-push feature <<<"$(message "Add the feature.")"
  printf 'Unsaved.\n' >>"$wt/notes.md"
  : >"$wt/stray.md"
  for loose in notes.md stray.md; do
    [ "$loose" = notes.md ] || : >"$wt/stray.md"
    run_log "$wt/bin/complete" feature <<<'Land too early'
    assert_rc 1 "bin/complete with uncommitted work in the worktree ($loose)"
    grep -q "feature's worktree has uncommitted changes" "${LAST_LOG}" ||
      die "bin/complete landed a branch whose worktree held uncommitted work ($loose)"
    [ -d "$wt" ] || die "bin/complete removed a worktree with uncommitted work ($loose)"
    printf '# Notes\n\nFeature.\n' >"$wt/notes.md"
    rm -f "$wt/stray.md"
  done
  base="$(git -C "$repo" rev-parse HEAD)"
  expect_ok "$wt/bin/complete" feature <<<"$(message "Land the feature.")"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
  grep -qx "bin/cleanup: removed feature" "${LAST_LOG}" || die "bin/complete did not clean up"
  [ ! -e "$wt" ] || die "bin/complete left the worktree"
  git -C "$repo" rev-parse -q --verify refs/heads/feature >/dev/null && die "bin/complete left the branch"
  git -C "$repo" rev-parse -q --verify refs/heads/other >/dev/null || die "bin/complete deleted another branch"
  [ -f "$repo/.worktrees/other/other.md" ] || die "bin/complete removed another branch's worktree"
  [ -d "$others" ] || die "bin/complete deleted another branch's temp files"
}

run_tests test_complete
