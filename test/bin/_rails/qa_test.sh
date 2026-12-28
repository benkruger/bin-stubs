#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load qa

test_qa_rails() {
  say "rails bin/qa"
  local repo stubs home log
  qa_repo
  : >"$log"
  run_log env PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails test/system/home_test.rb
  assert_rc 0 "rails bin/qa"
  grep -qx "bundle exec rails test:system test/system/home_test.rb" "$log" || die "rails bin/qa did not run the system tests"
  grep -q "^coverage $BIN_TMP_RUN/.*/coverage .*-rcoverage_home$" "$log" ||
    die "rails bin/qa did not send SimpleCov's results to the run folder"
  run_log env QA_COVERAGE=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 0 "rails bin/qa on system tests that cover less than SimpleCov's minimum"
  run_log env QA_COVERAGE=1 QA_SUMMARY="2 runs, 2 assertions, 1 failures, 0 errors, 0 skips" PATH="$stubs:$PATH" \
    HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 2 "rails bin/qa on a failing system test that also misses SimpleCov's minimum"
  grep -q "bin/qa: a system test failed" "${LAST_LOG}" || die "rails bin/qa passed a failing test SimpleCov's exit hid"
  run_log env QA_FAIL=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 1 "rails bin/qa on a failing system test"
  grep -q "bin/qa: a system test failed" "${LAST_LOG}" || die "rails bin/qa passed a failing system test"
  run_log env QA_WARN=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" rails
  assert_rc 1 "rails bin/qa on a run that printed a warning"
  grep -q "bin/qa: the run printed a warning" "${LAST_LOG}" || die "rails bin/qa passed a warning"
}

run_tests test_qa_rails
