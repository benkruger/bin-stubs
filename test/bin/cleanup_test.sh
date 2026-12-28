#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"

test_cleanup() {
  say "bin/cleanup removes the branch it is given, once its work is in main, and no other"
  local repo branch wts homes why
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "bin"
  run_log "$repo/bin/cleanup"
  assert_rc 2 "bin/cleanup with no branch"
  run_log "$repo/bin/cleanup" one two
  assert_rc 2 "bin/cleanup with two branches"
  run_log "$repo/bin/cleanup" nosuch
  assert_rc 1 "bin/cleanup with a branch that is not there"
  grep -qx "bin/cleanup: no branch nosuch" "${LAST_LOG}" || die "bin/cleanup did not say the branch is not there"
  wts="$repo/.worktrees"
  for branch in merged squashed open dirty gone; do
    expect_ok "$repo/bin/start" "$branch"
    printf '%s\n' "$branch" >"$wts/$branch/$branch.txt"
    git -C "$wts/$branch" add -A
    git -C "$wts/$branch" commit -q -m "$branch"
  done
  expect_ok "$repo/bin/start" fresh
  git -C "$repo" branch -q --no-track plain main
  git -C "$repo" merge -q --ff-only merged
  for branch in squashed dirty gone; do
    git -C "$repo" merge -q --squash "$branch" >/dev/null 2>&1
    git -C "$repo" commit -q -m "squash $branch"
  done
  echo "edit" >>"$wts/dirty/dirty.txt"
  git -C "$repo" switch -q -c here
  homes="$(dirname "$(tmp_home "$repo")")"
  for branch in main merged squashed plain open dirty gone fresh; do
    mkdir -p "$homes/$branch/kept"
  done
  litter "$homes"

  while IFS=: read -r branch why; do
    run_log "$repo/bin/cleanup" "$branch"
    assert_rc 1 "bin/cleanup of a branch to keep: $branch"
    grep -q "^bin/cleanup: kept $branch: $why" "${LAST_LOG}" || die "bin/cleanup did not say why it kept $branch: $(cat "${LAST_LOG}")"
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null || die "bin/cleanup deleted the $branch branch"
  done <<'EOF'
main:every branch lands on it
here:checked out at the repo root
open:its work is not in main
dirty:uncommitted changes in
fresh:started but nothing committed
EOF
  for branch in open dirty fresh; do
    [ -d "$wts/$branch" ] || die "bin/cleanup removed the $branch worktree"
    [ -d "$homes/$branch/kept" ] || die "bin/cleanup deleted the temp files of a branch it kept: $branch"
  done
  [ -d "$homes/main/kept" ] || die "bin/cleanup deleted the repo root's temp files"

  for branch in MAIN MERGED ''; do
    run_log "$repo/bin/cleanup" "$branch"
    assert_rc 1 "bin/cleanup of a name no branch has: '$branch'"
    grep -qxF "bin/cleanup: no branch $branch" "${LAST_LOG}" || die "bin/cleanup took '$branch' for a branch: $(cat "${LAST_LOG}")"
  done
  git -C "$repo" rev-parse -q --verify refs/heads/main >/dev/null || die "bin/cleanup MAIN deleted main"

  expect_ok "$repo/bin/cleanup" merged
  assert_eq "$(cat "${LAST_LOG}")" "bin/cleanup: removed merged" "all bin/cleanup printed"
  for branch in squashed plain gone; do
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null || die "bin/cleanup merged deleted the $branch branch too"
    [ -d "$homes/$branch/kept" ] || die "bin/cleanup merged deleted the temp files of $branch too"
  done
  [ -d "$wts/squashed" ] || die "bin/cleanup merged removed the squashed worktree too"
  rm -r "$wts/gone"
  expect_ok "$wts/squashed/bin/cleanup" squashed
  for branch in plain gone; do
    expect_ok "$repo/bin/cleanup" "$branch"
  done
  for branch in merged squashed plain gone; do
    git -C "$repo" rev-parse -q --verify "refs/heads/$branch" >/dev/null && die "bin/cleanup left the $branch branch"
    [ ! -e "$wts/$branch" ] || die "bin/cleanup left the $branch worktree"
    [ ! -e "$homes/$branch" ] || die "bin/cleanup left the temp files of $branch"
  done
  return 0
}

run_tests test_cleanup
