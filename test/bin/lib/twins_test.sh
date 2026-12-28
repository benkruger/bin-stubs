#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load gate

test_twins() {
  say "bin/test pairs each source with its test, and names a source with no test and a test with no source"
  local repo
  twins_repo
  run_log env APP_DIR="$repo/app" SUMMARY='{}' "$repo/bin/_x/test" src
  assert_eq "$(grep '^run ' "${LAST_LOG}")" "run tests/one.x" "the tests a named folder runs"
  touch "$repo/app/src/two.x" "$repo/app/tests/three.x"
  run_log env APP_DIR="$repo/app" SUMMARY='{}' "$repo/bin/_x/test" --all
  assert_rc 1 "a source and a test with no twin"
  grep -qxF "bin/test: no mirrored test for src/two.x → tests/two.x" "${LAST_LOG}" || die "a source with no test was not named"
  grep -qxF "bin/test: no source for test tests/three.x → src/three.x" "${LAST_LOG}" || die "a test with no source was not named"
}

run_tests test_twins
