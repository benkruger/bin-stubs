#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_migrate_routing() {
  say "bin/migrate runs the migrate script of the one app it names"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  printf 'web\npy\n' >"$repo/.apps"
  mkdir "$repo/py"
  saying "$repo/web/bin/migrate" "echo \"\${PWD##*/} migrated\""
  expect_ok "$repo/bin/migrate" web
  assert_eq "$(cat "${LAST_LOG}")" "web migrated" "what bin/migrate ran"
  run_log "$repo/bin/migrate" py
  assert_rc 2 "bin/migrate on an app with no migrate script"
  assert_eq "$(cat "${LAST_LOG}")" "bin/migrate: py/bin/migrate does not exist" "what it said"
}

run_tests test_migrate_routing
