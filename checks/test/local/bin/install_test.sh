#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"

in_repo() {
  (cd "$repo" && env HOME="$WORK/home" PATH="$WORK/home/.local/bin:$WORK/claude:$PATH" "$@")
}

test_installed() {
  say "the installed commands take a change from start to landed in a repo that holds bin-stubs's files"
  local repo origin="$WORK/origin.git" rule=.claude/rules/own.md base
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" shell
  saying "$repo/tool/test/run" 'set -euo pipefail' 'echo "tool tests ran"'
  add_app "$repo/tool" shell
  git -C "$repo" add -A
  git -C "$repo" commit -q -m primed
  git init -q --bare "$origin"
  git -C "$repo" remote add origin "$origin"
  git -C "$repo" push -q -u origin main
  base="$(git -C "$repo" rev-parse HEAD)"
  saying "$WORK/claude/claude" 'cat >/dev/null' "echo reviewed >>\"$WORK/reviews\"" \
    "echo '{\"structured_output\": {\"findings\": []}}'"
  expect_ok env HOME="$WORK/home" "$BIN_STUBS/local/bin/install"

  expect_ok in_repo start feature
  printf '# Own\n\nA rule this repo wrote.\n' >"$repo/.worktrees/feature/$rule"
  expect_ok in_repo commit --no-push feature <<<"$(message "Add a rule.")"
  expect_ok in_repo finish feature <<<"$(message "Land the rule.")"
  grep -qx "cleanup: removed feature" "${LAST_LOG}" || die "finish did not clean up"
  assert_eq "$(git -C "$repo" rev-parse HEAD^)" "$base" "one commit on main"
  assert_eq "$(git -C "$origin" rev-parse main)" "$(git -C "$repo" rev-parse HEAD)" "the push of main"
  assert_eq "$(cat "$WORK/reviews")" "reviewed" "the reviews of a rule committed on a branch, then landed"

  printf '# Own\n\n%081d\n' 0 >"$repo/$rule"
  run_log in_repo commit --no-push main <<<"$(message "Widen the rule.")"
  assert_rc 1 "a rule over a cap the real guards set"
  grep -qF "$rule:3: 81 characters (cap 80)" "${LAST_LOG}" || die "commit did not name the cap a rule is over"
}

run_tests test_installed
