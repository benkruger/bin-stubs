#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_shell_format() {
  say "shell bin/format reports an unformatted script, and rewrites it only with --fix"
  local app
  committed_app
  cp "$app/$SOURCE" "$WORK/clean"
  printf 'if true; then\necho one\nfi\n' >>"$app/$SOURCE"
  expect_fail leaf format "$SOURCE"
  grep -qx "echo one" "$app/$SOURCE" || die "shell format rewrote the source without --fix"
  expect_ok leaf format --fix "$SOURCE"
  grep -qx "  echo one" "$app/$SOURCE" || die "shell format --fix did not rewrite the source"
  expect_ok leaf format
}

run_tests test_shell_format
