#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load local_app

test_local_lint() {
  say "local bin/lint passes a clean script, and names a finding"
  local app
  local_app
  expect_ok "$app/bin/lint"
  saying "$app/commands/one" "echo \$1"
  expect_fail "$app/bin/lint"
  grep -qF "SC2086" "${LAST_LOG}" || die "local bin/lint did not name the finding"
}

run_tests test_local_lint
