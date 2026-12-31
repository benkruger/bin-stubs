#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load open

test_open_javascript() {
  say "javascript bin/open"
  local repo log
  open_repo
  stubbed "$repo/bin/open" javascript
  assert_rc 0 "javascript bin/open"
  grep -qx "npm run dev -- --host 127.0.0.1 --open" "$log" || die "javascript bin/open ran the wrong command"
}

run_tests test_open_javascript
