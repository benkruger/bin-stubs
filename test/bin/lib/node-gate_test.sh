#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

tallied() {
  printf '%s\n' "$1" >"$WORK/log"
  here="$BIN_STUBS/bin/_typescript" bash -c '. "$1"; tally "$2"' _ "$BIN_STUBS/bin/lib/node-gate.sh" "$WORK/log"
}

test_node_tally() {
  say "a Vitest app's bin/ci counts the tests bin/test says passed, and no other line"
  assert_eq "$(tallied 'bin/test: 3 passed')" "3 passed" "the tests a run counted"
  assert_eq "$(tallied 'bin/test: coverage bar held on 3 source(s)')" "" "a run that counted none"
}

run_tests test_node_tally
