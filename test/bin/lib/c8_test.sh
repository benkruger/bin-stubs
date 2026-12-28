#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load gate

test_c8() {
  say "a Node app's source passes at 100% and fails below it"
  local repo app summary
  twins_repo
  app="$(cd "$repo/app" && pwd)"
  summary="$(jq -n --arg file "$app/src/one.x" '{ pct: 100 } as $p | { ($file): { functions: $p, lines: $p, branches: $p, statements: $p } }')"
  expect_ok env APP_DIR="$app" SUMMARY="$summary" "$repo/bin/_x/test" --all
  run_log env APP_DIR="$app" SUMMARY="${summary//: 100/: 50}" "$repo/bin/_x/test" --all
  assert_rc 1 "a source below 100%"
  grep -qF "bin/test: src/one.x at 50.00 functions, 50.00 lines" "${LAST_LOG}" || die "a source below 100% was not named"
}

run_tests test_c8
