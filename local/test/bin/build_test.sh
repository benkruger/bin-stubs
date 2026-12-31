#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load local_app

test_local_build() {
  say "local bin/build passes scripts that parse, and names one that does not"
  local app
  local_app
  expect_ok "$app/bin/build"
  saying "$app/commands/one" 'if true; then'
  expect_fail "$app/bin/build"
  grep -q "commands/one: line 3: syntax error" "${LAST_LOG}" || die "local bin/build did not name the script"
}

run_tests test_local_build
