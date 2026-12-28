#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"

eslint_probe() {
  (cd "$BIN_STUBS" && PATH="$1:$PATH" bash -c '. "$1"; . "$2"; eslint_files a.ts 2>&1' _ \
    "$BIN_STUBS/bin/lib/tmp.sh" "$BIN_STUBS/bin/lib/eslint.sh")
}

test_eslint_files() {
  say "the shared ESLint run prints what no tool checks first and fails when ESLint does"
  local stubs="$WORK/node-stub"
  saying "$stubs/node" 'echo finding' 'echo crash >&2' 'echo unchecked >&3' "exit \"\$NODE_RC\""
  NODE_RC=2 run_log eslint_probe "$stubs"
  assert_rc 1 "an ESLint run that fails"
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "unchecked finding crash " "the order the ESLint run printed in"
  NODE_RC=0 run_log eslint_probe "$stubs"
  assert_rc 0 "an ESLint run that passes"
}

run_tests test_eslint_files
