#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

quiet() {
  bash -c '. "$1"; shift; run_quiet "$@"' _ "$BIN_STUBS/bin/_rails/_run_quiet" "$@"
}

test_run_quiet() {
  say "Rails' run_quiet shows a step's output only when it fails"
  run_log quiet passes echo hidden
  assert_rc 0 "run_quiet on a passing step"
  grep -qx "  ✓ passes" "${LAST_LOG}" || die "run_quiet did not report a passing step"
  grep -q "hidden" "${LAST_LOG}" && die "run_quiet showed a passing step's output"
  run_log quiet breaks sh -c "echo shown; exit 3"
  assert_rc 3 "run_quiet on a failing step"
  grep -qx "  ✗ breaks" "${LAST_LOG}" || die "run_quiet did not report a failing step"
  grep -qx "shown" "${LAST_LOG}" || die "run_quiet hid a failing step's output"
  expect_ok forgetting quiet passes true
  run_log forgetting quiet breaks sh -c "exit 3"
  assert_rc 3 "run_quiet on a failing step bash forgot"
}

run_tests test_run_quiet
