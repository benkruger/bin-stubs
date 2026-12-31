#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"

test_checks_test() {
  say "checks/bin/test runs the dated checks and the guards, then the repo's own tests"
  local repo run soon far
  repo="$(new_repo)"
  keep "$repo"
  run="$repo/checks/bin/test"
  mkdir -p "$repo/checks/bin"
  cp "$BIN_STUBS/checks/bin/test" "$run"
  saying "$repo/checks/bin/guards" 'echo guards'
  expect_ok "$run"
  assert_eq "$(cat "${LAST_LOG}")" guards "what ran in a repo with no checks and no tests of its own"
  saying "$repo/checks/test/run" "echo \"tests: \$*\""
  soon="$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)"
  far="$(date -v+31d +%F 2>/dev/null || date -d '+31 days' +%F)"
  saying "$repo/checks/pass" "revisit=$soon" 'echo pass'
  expect_ok "$run"
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "pass guards tests:  " "what a full run ran"
  expect_ok "$run" --changed bin/tool
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "pass guards tests: --changed bin/tool " "what a run of changed files ran"
  expect_ok "$run" bin/tool
  assert_eq "$(cat "${LAST_LOG}")" "tests: bin/tool" "what a run of one file ran"
  saying "$repo/checks/red" "revisit=$soon" 'exit 1'
  expect_fail "$run"
  rm "$repo/checks/red"
  saying "$repo/checks/far" "revisit=$far"
  expect_fail "$run"
  grep -qx "bin/test: checks/far needs a revisit=YYYY-MM-DD line at most 30 days out" "${LAST_LOG}" || die "a check dated too far out passed"
  rm "$repo/checks/far"
  saying "$repo/checks/bin/guards" 'exit 1'
  expect_fail "$run"
  saying "$repo/checks/bin/guards"
  saying "$repo/checks/test/run" 'exit 1'
  expect_fail "$run"
}

run_tests test_checks_test
