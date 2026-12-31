#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_one_app() {
  say "a one-app script refuses an app with no script of its name"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  add_app "$repo/py" python
  run_log "$repo/bin/qa" py
  assert_rc 2 "bin/qa on an app with no qa script"
  grep -qx "bin/qa: py/bin/qa does not exist" "${LAST_LOG}" || die "bin/qa did not say the app has no qa"
  run_log "$repo/bin/qa" nothing
  assert_rc 2 "bin/qa on a folder that is no app"
  grep -qxF "usage: bin/qa [app] [args...]; .apps lists py" "${LAST_LOG}" || die "bin/qa on a folder that is no app gave no usage"
}

run_tests test_one_app
