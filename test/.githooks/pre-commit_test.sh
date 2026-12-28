#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"

in_dir() {
  local dir="$1"
  shift
  (cd "$dir" && "$@")
}

test_pre_commit() {
  say "the pre-commit hook passes only a commit bin/commit made"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  run_log in_dir "$repo" "$BIN_STUBS/.githooks/pre-commit"
  assert_rc 1 "a commit with no marker"
  grep -q "commit with bin/commit <branch>, the message on its standard input;" "${LAST_LOG}" || die "the pre-commit hook passed a commit bin/commit did not make"
  printf 'nonce-1\n' >"$repo/.git/flow-commit-marker"
  run_log in_dir "$repo" env FLOW_COMMIT_NONCE=nonce-2 "$BIN_STUBS/.githooks/pre-commit"
  assert_rc 1 "a commit whose nonce does not match the marker"
  [ ! -e "$repo/.git/flow-commit-marker" ] || die "the pre-commit hook left its marker behind"
  printf 'nonce-1\n' >"$repo/.git/flow-commit-marker"
  expect_ok in_dir "$repo" env FLOW_COMMIT_NONCE=nonce-1 "$BIN_STUBS/.githooks/pre-commit"
}

run_tests test_pre_commit
