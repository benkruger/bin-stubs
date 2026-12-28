#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load open

test_open_typescript() {
  say "typescript bin/open"
  local repo log
  open_repo
  stubbed "$repo/bin/open" typescript
  assert_rc 0 "typescript bin/open"
  grep -qx "npm run dev -- --host 127.0.0.1 --open" "$log" || die "typescript bin/open ran the wrong command"
}

run_tests test_open_typescript
