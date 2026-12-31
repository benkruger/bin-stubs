#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load local_app

test_twins() {
  say "local pairs each command with its test, once, and names one with no pair"
  local app
  local_app
  saying "$app/bin/pairs" ". \"\${BASH_SOURCE[0]%/*}/../lib/twins.sh\"" ". \"\${BASH_SOURCE[0]%/*}/../lib/sources.sh\"" \
    "pair_files \"\$@\"" "printf '%s\\n' \"\${TWINS[@]}\""
  expect_ok "$app/bin/pairs" commands/one test/commands/one_test.sh
  assert_eq "$(cat "${LAST_LOG}")" "test/commands/one_test.sh" "the test a command and its test are paired to"
  mv "$app/commands/one" "$app/commands/two"
  run_log "$app/bin/pairs"
  grep -qxF "bin/test: no mirrored test for commands/two → test/commands/two_test.sh" "${LAST_LOG}" || die "a command with no test was not named"
  grep -qxF "bin/test: no source for test test/commands/one_test.sh → commands/one" "${LAST_LOG}" || die "a test with no command was not named"
  expect_fail "$app/bin/pairs" test/run
  assert_eq "$(cat "${LAST_LOG}")" "bin/test: found no source or test in test/run" "a run on a file that is neither"
}

run_tests test_twins
