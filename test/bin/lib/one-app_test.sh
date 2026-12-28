#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

test_one_app() {
  say "a one-app script refuses an app with no script of its name"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/py"
  printf '[project]\nname = "py"\n' >"$repo/py/pyproject.toml"
  run_log "$repo/bin/qa" py
  assert_rc 2 "bin/qa on an app with no qa script"
  grep -qx "bin/qa: a python app has no bin/qa" "${LAST_LOG}" || die "bin/qa did not say the app has no qa"
  run_log "$repo/bin/qa" nothing
  assert_rc 2 "bin/qa on a folder that is no app"
  grep -q "^usage: bin/qa \[app\] \[args...\]" "${LAST_LOG}" || die "bin/qa on a folder that is no app gave no usage"
}

run_tests test_one_app
