#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"

test_local() {
  say "the commands' own tests pass, and run every line of the commands"
  expect_ok "$BIN_STUBS/local/bin/test"
}

run_tests test_local
