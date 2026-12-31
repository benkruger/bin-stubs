#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_open() {
  say "$lang bin/open"
  local app log
  open_app
  stubbed "$app/bin/open"
  assert_rc 0 "$lang bin/open"
  grep -qx "npm run dev -- --host 127.0.0.1 --open" "$log" || die "$lang bin/open ran the wrong command"
}

run_tests test_open
