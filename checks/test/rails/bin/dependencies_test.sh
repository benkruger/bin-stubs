#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load open

test_rails_dependencies() {
  say "Rails' bin/dependencies only updates the app's gems"
  local stubs="$WORK/deps" app="$WORK/deps-app" calls="$WORK/deps-calls"
  mkdir -p "$stubs"
  give_bin rails "$app"
  make_stub "$stubs" bundle
  expect_ok env CI=1 STUB_LOG="$calls" PATH="$stubs:$PATH" "$app/bin/dependencies"
  assert_eq "$(cat "$calls")" "bundle update --all" "the tools Rails bin/dependencies ran"
}

run_tests test_rails_dependencies
