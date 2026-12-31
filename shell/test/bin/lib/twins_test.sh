#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps

test_twins() {
  say "shell pairs each script with its test, once, and names one with no pair"
  local app
  fresh_app
  saying "$app/bin/pairs" ". \"\${BASH_SOURCE[0]%/*}/lib/twins.sh\"" ". \"\${BASH_SOURCE[0]%/*}/lib/sources.sh\"" \
    "pair_files \"\$@\"" "printf '%s\\n' \"\${TWINS[@]}\""
  expect_ok leaf pairs add test/add_test.sh
  assert_eq "$(cat "${LAST_LOG}")" "test/add_test.sh" "the test a script and its test are paired to"
  mv "$app/add" "$app/sum"
  run_log leaf pairs
  said "bin/test: no mirrored test for sum → test/sum_test.sh"
  said "bin/test: no source for test test/add_test.sh → add"
  expect_fail leaf pairs test/run
  assert_eq "$(cat "${LAST_LOG}")" "bin/test: found no source or test in test/run" "a run on a file that is neither"
}

run_tests test_twins
