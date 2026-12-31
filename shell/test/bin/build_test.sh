#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_shell_build() {
  say "shell bin/build passes scripts that parse, and names one that does not"
  local app
  committed_app
  expect_ok leaf build
  saying "$app/broken" 'if true; then' '  echo x'
  expect_fail leaf build
  grep -q "broken: line [0-9]*: syntax error" "${LAST_LOG}" || die "shell build let a script bash cannot parse through"
}

run_tests test_shell_build
