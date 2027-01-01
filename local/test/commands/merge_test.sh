#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

merges() { run_log at "$repo" merge "$1" <<<"$(message "${2:-Land it.}")"; }

refused() {
  local base
  base="$(git -C "$repo" rev-parse main)"
  merges "$1"
  assert_rc 1 "$3"
  grep -qF "$2" "$LAST_LOG" || die "$3 was not refused by reason"
  assert_eq "$(git -C "$repo" rev-parse main)" "$base" "main after $3"
}

test_merge() {
  say "merge squashes a branch onto main through commit"
  local repo wt base
  repo="$(new_repo)"
  with_origin "$repo"
  wt="$repo/.worktrees/feature"
  run_log at "$repo" merge
  assert_rc 2 "merge with no arguments"
  refused a/b "merge: unsafe branch name: 'a/b'; it cannot hold a slash" "a branch with a slash"
  refused main "merge: unsafe branch name: 'main'" "main"
  refused nosuch "no branch nosuch" "a missing branch"
  expect_ok at "$repo" start feature
  refused feature "no changes to commit" "a branch with nothing new"
  printf '\nFeature.\n' >>"$wt/notes.md"
  refused feature "feature's worktree has uncommitted changes" "a branch with uncommitted work"
  save "$wt" feature
  printf '# Other\n' >"$repo/other.md"
  refused feature "the repo root has uncommitted changes" "a dirty root"
  save "$repo" "main moved on"
  refused feature "main has moved on since feature started" "a branch main has left behind"
  git -C "$wt" merge -q --no-edit main
  mkdir "$repo/.worktrees/dependencies"
  refused feature "main is locked while its packages update" "a branch while packages update"
  rmdir "$repo/.worktrees/dependencies"

  base="$(git -C "$repo" rev-parse HEAD)"
  merges feature "Land the feature."
  assert_rc 0 "a green squash"
  assert_eq "$(git -C "$repo" log -1 --format=%s)" "Land the feature." "the squash's message"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$repo" rev-parse 'HEAD^{tree}')" "$(git -C "$repo" rev-parse 'feature^{tree}')" "the squash's tree"
  assert_eq "$(git -C "$repo-origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
}

test_undone() {
  say "a merge that fails or is cut short leaves main as it was"
  local repo cut tries=0 base
  repo="$(new_repo)"
  with_origin "$repo"
  git -C "$repo" switch -q -c red
  saying "$repo/checks/red" 'exit 1'
  save "$repo" red
  git -C "$repo" switch -q main
  refused red "red did not land; main is back where it was" "a red squash"
  git -C "$repo" switch -q -c feature
  printf '\nFeature.\n' >>"$repo/notes.md"
  save "$repo" feature
  git -C "$repo" switch -q main
  saying "$repo-origin/hooks/pre-receive" 'exit 1'
  refused feature "feature did not land; main is back where it was" "a squash the remote refused"

  base="$(git -C "$repo" rev-parse main)"
  saying "$repo/checks/hang" "touch \"$WORK/hung\"" 'sleep 30'
  printf 'checks/hang\n' >>"$repo/.git/info/exclude"
  (cd "$repo" && exec "${OWN_GROUP[@]}" merge feature) <<<"$(message "Land it.")" >"$WORK/cut.log" 2>&1 &
  cut="$!"
  until [ -e "$WORK/hung" ]; do
    tries=$((tries + 1))
    [ "$tries" -le 300 ] || die "merge never reached bin/ci"
    sleep 0.1
  done
  kill -TERM -- "-$cut"
  wait "$cut" || true
  grep -q "interrupted; feature did not land and main is back where it was" "$WORK/cut.log" ||
    die "an interrupted merge did not say it was undone: $(cat "$WORK/cut.log")"
  assert_eq "$(git -C "$repo" rev-parse HEAD)" "$base" "main after an interrupted merge"
  [ -z "$(git -C "$repo" status --porcelain)" ] || die "an interrupted merge left the root dirty"
}

test_root_branch() {
  say "a branch checked out at the repo root lands too, in a repo with no remote"
  local repo base
  repo="$(new_repo)"
  base="$(git -C "$repo" rev-parse HEAD)"
  git -C "$repo" switch -q -c rootwork
  printf '\nRoot work.\n' >>"$repo/notes.md"
  save "$repo" "root work"
  git -C "$repo" switch -q -c other
  refused rootwork "is on other, not main" "a root on another branch"
  git -C "$repo" switch -q rootwork
  merges rootwork
  assert_rc 0 "the root's own branch"
  assert_eq "$(git -C "$repo" branch --show-current)" main "the root after landing its own branch"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main from the root's branch"
}

run_tests test_merge test_undone test_root_branch
