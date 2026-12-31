#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

test_cleanup() {
  say "cleanup removes the branch it is given, once its work is in main, and no other"
  local repo branch wts homes why
  repo="$(new_repo)"
  run_log at "$repo" cleanup
  assert_rc 2 "cleanup with no branch"
  run_log at "$repo" cleanup nosuch
  assert_rc 1 "cleanup with a branch that is not there"
  assert_eq "$(cat "$LAST_LOG")" "cleanup: no branch nosuch" "what cleanup said of a branch that is not there"
  wts="$repo/.worktrees"
  for branch in merged squashed open dirty gone; do
    expect_ok at "$repo" start "$branch"
    printf '%s\n' "$branch" >"$wts/$branch/$branch.txt"
    save "$wts/$branch" "$branch"
  done
  expect_ok at "$repo" start fresh
  git -C "$repo" merge -q --ff-only merged
  for branch in squashed dirty gone; do
    git -C "$repo" merge -q --squash "$branch" >/dev/null
    git -C "$repo" commit -q -m "squash $branch"
  done
  echo "edit" >>"$wts/dirty/dirty.txt"
  git -C "$repo" switch -q -c here
  homes="$(dirname "$(home_of "$repo")")"
  for branch in main merged squashed open dirty gone fresh; do
    mkdir -p "$homes/$branch/kept"
  done
  litter "$homes"

  while IFS=: read -r branch why; do
    run_log at "$repo" cleanup "$branch"
    assert_rc 1 "cleanup of a branch to keep: $branch"
    grep -q "^cleanup: kept $branch: $why" "$LAST_LOG" || die "cleanup did not say why it kept $branch"
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null || die "cleanup deleted the $branch branch"
    [ ! -d "$wts/$branch" ] || [ -d "$homes/$branch/kept" ] || die "cleanup deleted the temp files of a branch it kept: $branch"
  done <<'EOF'
main:every branch lands on it
here:checked out at the repo root
open:its work is not in main
dirty:uncommitted changes in
fresh:started but nothing committed
EOF
  for branch in open dirty fresh; do
    [ -d "$wts/$branch" ] || die "cleanup removed the $branch worktree"
  done

  expect_ok at "$repo" cleanup merged
  assert_eq "$(cat "$LAST_LOG")" "cleanup: removed merged" "all cleanup printed"
  [ -d "$wts/squashed" ] && [ -d "$homes/squashed/kept" ] || die "cleanup merged took the squashed branch's files too"
  rm -r "$wts/gone"
  expect_ok at "$wts/squashed" cleanup squashed
  expect_ok at "$repo" cleanup gone
  for branch in merged squashed gone; do
    ! git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null || die "cleanup left the $branch branch"
    [ ! -e "$wts/$branch" ] || die "cleanup left the $branch worktree"
    [ ! -e "$homes/$branch" ] || die "cleanup left the temp files of $branch"
  done
}

run_tests test_cleanup
