#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"
load open

test_open_routing() {
  say "bin/open runs the open script of the one app it names"
  local repo
  open_repo
  mkdir -p "$repo/py"
  printf '[project]\nname = "py"\n' >"$repo/py/pyproject.toml"
  stubbed "$repo/bin/open" py
  assert_rc 2 "bin/open on an app with no open script"
  grep -qx "bin/open: a python app has no bin/open" "${LAST_LOG}" || die "bin/open did not say the app has no open"
  stubbed "$repo/bin/open"
  assert_rc 2 "bin/open with no app at the root"
  grep -q "^usage: bin/open \[app\] \[args...\]" "${LAST_LOG}" || die "bin/open with no app gave no usage"
}

run_tests test_open_routing
