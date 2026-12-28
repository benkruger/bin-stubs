#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load qa

test_qa_rails() {
  say "rails bin/qa"
  local repo log
  qa_repo
  stubbed "$repo/bin/qa" rails test/system/home_test.rb
  assert_rc 0 "rails bin/qa"
  grep -qx "bundle exec rails test:system test/system/home_test.rb" "$log" || die "rails bin/qa did not run the system tests"
  grep -q "^coverage $BIN_TMP_RUN/.*/coverage .*-rcoverage_home$" "$log" ||
    die "rails bin/qa did not send SimpleCov's results to the run folder"
  stubbed QA_COVERAGE=1 "$repo/bin/qa" rails
  assert_rc 0 "rails bin/qa on system tests that cover less than SimpleCov's minimum"
  stubbed QA_COVERAGE=1 QA_SUMMARY="2 runs, 2 assertions, 1 failures, 0 errors, 0 skips" "$repo/bin/qa" rails
  assert_rc 2 "rails bin/qa on a failing system test that also misses SimpleCov's minimum"
  grep -q "bin/qa: a system test failed" "${LAST_LOG}" || die "rails bin/qa passed a failing test SimpleCov's exit hid"
  stubbed QA_FAIL=1 "$repo/bin/qa" rails
  assert_rc 1 "rails bin/qa on a failing system test"
  grep -q "bin/qa: a system test failed" "${LAST_LOG}" || die "rails bin/qa passed a failing system test"
  stubbed QA_WARN=1 "$repo/bin/qa" rails
  assert_rc 1 "rails bin/qa on a run that printed a warning"
  grep -q "bin/qa: the run printed a warning" "${LAST_LOG}" || die "rails bin/qa passed a warning"
}

run_tests test_qa_rails
