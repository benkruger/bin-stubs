#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load open

test_rails_dependencies() {
  say "Rails' bin/dependencies only updates the app's gems"
  local stubs="$WORK/deps" app="$WORK/deps-app" calls="$WORK/deps-calls"
  mkdir -p "$stubs" "$app"
  make_stub "$stubs" bundle
  expect_ok env STUB_LOG="$calls" PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_rails/dependencies"
  assert_eq "$(cat "$calls")" "bundle update --all" "the tools Rails bin/dependencies ran"
}

run_tests test_rails_dependencies
