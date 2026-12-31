#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load gate

linting() {
  # shellcheck source=/dev/null
  . "$LIB/gated.sh"
  eslint_files a.ts 2>&1
}

eslint_probe() {
  export -f linting
  PATH="$1:$PATH" LIB="$BIN_STUBS/$lang/bin/lib" helper_probe "$BIN_STUBS" "$lang/bin/lib/eslint.sh" linting
}

test_eslint_files() {
  say "the ESLint run prints what no tool checks first and fails when ESLint does"
  local stubs="$WORK/node-stub"
  saying "$stubs/node" 'echo finding' 'echo crash >&2' 'echo unchecked >&3' "exit \"\$NODE_RC\""
  NODE_RC=2 run_log eslint_probe "$stubs"
  assert_rc 1 "an ESLint run that fails"
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "unchecked finding crash " "the order the ESLint run printed in"
  NODE_RC=0 run_log eslint_probe "$stubs"
  assert_rc 0 "an ESLint run that passes"
}

run_tests test_eslint_files
