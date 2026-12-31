#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_qa_routing() {
  say "bin/qa runs the qa script of the one app it names"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  printf 'web\n' >"$repo/.apps"
  saying "$repo/web/bin/qa" "echo \"\${PWD##*/} checked with: \$*\""
  expect_ok "$repo/bin/qa" web e2e/home.spec.ts
  assert_eq "$(cat "${LAST_LOG}")" "web checked with: e2e/home.spec.ts" "what bin/qa ran"
  run_log "$repo/bin/qa"
  assert_rc 2 "bin/qa with no app"
}

run_tests test_qa_routing
