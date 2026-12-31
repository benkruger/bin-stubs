#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_open_routing() {
  say "bin/open runs the open script of the one app it names"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  printf 'web\npy\n' >"$repo/.apps"
  mkdir "$repo/py"
  saying "$repo/web/bin/open" "echo \"\${PWD##*/} opened with: \$*\""
  expect_ok "$repo/bin/open" web --port 4001
  assert_eq "$(cat "${LAST_LOG}")" "web opened with: --port 4001" "what bin/open ran"
  run_log "$repo/bin/open" py
  assert_rc 2 "bin/open on an app with no open script"
  grep -qx "bin/open: py/bin/open does not exist" "${LAST_LOG}" || die "bin/open did not say the app has no open"
  run_log "$repo/bin/open"
  assert_rc 2 "bin/open with no app at the root"
  grep -q "^usage: bin/open \[app\] \[args...\]" "${LAST_LOG}" || die "bin/open with no app gave no usage"
}

run_tests test_open_routing
