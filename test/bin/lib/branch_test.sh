#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"

in_branch() {
  (
    cd "$1" || exit
    shift
    # shellcheck source=../../../bin/lib/branch.sh
    . "$BIN_STUBS/bin/lib/branch.sh"
    "$@"
  )
}

test_check_branch() {
  say "a branch name git or a folder cannot hold is refused"
  run_log in_branch "$WORK" check_branch feature
  assert_rc 0 "a plain branch name"
  run_log in_branch "$WORK" check_branch a/b
  assert_rc 1 "a branch name with a slash"
  run_log in_branch "$WORK" check_branch bad..name
  assert_rc 1 "a branch name git refuses"
  assert_eq "$(cat "${LAST_LOG}")" "bin/${0##*/}: unsafe branch name: 'bad..name'" "what the refusal says"
}

test_pull_upstream() {
  say "a pull takes what the upstream has and stops the script when it cannot"
  local repo behind
  repo="$(new_repo)"
  behind="$WORK/behind"
  run_log in_branch "$repo" pull_upstream
  assert_rc 1 "a branch with no upstream"
  git clone -q "$repo" "$behind"
  git -C "$repo" -c core.hooksPath=/dev/null commit -q --allow-empty -m more
  run_log in_branch "$behind" pull_upstream
  assert_rc 0 "a branch behind its upstream"
  assert_eq "$(git -C "$behind" rev-parse HEAD)" "$(git -C "$repo" rev-parse HEAD)" "the commit pulled"
  mv "$repo" "$repo-gone"
  run_log in_branch "$behind" eval 'pull_upstream || true; echo went on'
  [ "$LAST_RC" -ne 0 ] || die "a pull that failed did not stop the script"
}

test_hooks_on() {
  say "the hooks are switched on once, and a repo's own hooks path stays"
  local repo
  repo="$(new_repo)"
  in_branch "$repo" hooks_on
  assert_eq "$(git -C "$repo" config --get core.hooksPath)" .githooks "the hooks path of a repo with none"
  git -C "$repo" config core.hooksPath own
  in_branch "$repo" hooks_on
  assert_eq "$(git -C "$repo" config --get core.hooksPath)" own "the hooks path a repo set itself"
}

run_tests test_check_branch test_pull_upstream test_hooks_on
