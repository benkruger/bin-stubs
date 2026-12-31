#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load local_app

test_local_format() {
  say "local bin/format reports an unformatted script, and rewrites it only with --fix"
  local app
  local_app
  expect_ok "$app/bin/format"
  saying "$app/commands/one" 'if true; then' 'echo one' 'fi'
  expect_fail "$app/bin/format"
  grep -qx "echo one" "$app/commands/one" || die "local bin/format rewrote a script without --fix"
  expect_ok "$app/bin/format" --fix
  grep -qx "  echo one" "$app/commands/one" || die "local bin/format --fix did not rewrite the script"
}

run_tests test_local_format
