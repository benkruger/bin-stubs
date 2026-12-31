#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_shell_dependencies() {
  say "shell bin/dependencies says it has no packages"
  expect_ok "$BIN_STUBS/shell/bin/dependencies"
  assert_eq "$(cat "${LAST_LOG}")" "bin/dependencies: this app has no packages" "what it said"
}

run_tests test_shell_dependencies
