#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load local_app

test_local_ci() {
  say "local bin/ci passes a clean app, and fails one with a failing test"
  local app
  local_app
  expect_ok "$app/bin/ci"
  grep -qx "bin/ci: gate green (main) — 1 passed." "${LAST_LOG}" || die "a green ci did not say so"
  saying "$app/test/commands/one_test.sh" 'exit 1'
  expect_fail "$app/bin/ci"
  grep -qxF "bin/ci: gate RED (main) — step 'test' failed (above)." "${LAST_LOG}" || die "a red ci did not name its step"
}

run_tests test_local_ci
