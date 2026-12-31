#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load local_app

test_local() {
  say "the commands' own tests pass, and run every line of the commands"
  expect_ok "$BIN_STUBS/local/bin/test"
}

test_local_twins() {
  say "local bin/test passes tests that pass, one at a time from its knob, and names one that fails"
  local app
  local_app
  saying "$app/commands/two" 'echo two'
  saying "$app/test/commands/two_test.sh" 'sleep 0.3'
  expect_ok env BIN_KNOB_FILES=1 "$app/bin/test"
  assert_eq "$(cat "${LAST_LOG}")" "bin/test: 2 passed" "what passing tests printed"
  saying "$app/test/commands/one_test.sh" 'echo "one is red"' 'exit 1'
  expect_fail "$app/bin/test"
  assert_eq "$(cat "${LAST_LOG}")" $'one is red\nbin/test: test/commands/one_test.sh failed' "what a failing test printed"
}

run_tests test_local test_local_twins
