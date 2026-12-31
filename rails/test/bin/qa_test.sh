#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_qa_rails() {
  say "rails bin/qa"
  local app stubs log
  stub_app bundle
  cat >>"$stubs/bundle" <<'EOF'
[ "$1" = exec ] || exit 0
printf 'coverage %s %s\n' "${BIN_COVERAGE_PATH:-}" "${RUBYOPT:-}" >>"$STUB_LOG"
[ -z "${QA_WARN:-}" ] || echo "DEPRECATION WARNING: an old call"
[ -z "${QA_FAIL:-}" ] || exit 1
[ -z "${QA_COVERAGE:-}" ] || echo "${QA_SUMMARY:-1 runs, 1 assertions, 0 failures, 0 errors, 0 skips}"
[ -z "${QA_COVERAGE:-}" ] || exit 2
EOF
  stubbed "$app/bin/qa" test/system/home_test.rb
  assert_rc 0 "rails bin/qa"
  grep -qx "bundle exec rails test:system test/system/home_test.rb" "$log" || die "rails bin/qa did not run the system tests"
  grep -q "^coverage $TMPDIR/.*/coverage .*-rcoverage_home$" "$log" ||
    die "rails bin/qa did not send SimpleCov's results to the run folder"
  stubbed QA_COVERAGE=1 "$app/bin/qa"
  assert_rc 0 "rails bin/qa on system tests that cover less than SimpleCov's minimum"
  stubbed QA_COVERAGE=1 QA_SUMMARY="2 runs, 2 assertions, 1 failures, 0 errors, 0 skips" "$app/bin/qa"
  assert_rc 2 "rails bin/qa on a failing system test that also misses SimpleCov's minimum"
  said "bin/qa: a system test failed" "bin/qa passed a failing test SimpleCov's exit hid"
  stubbed QA_FAIL=1 "$app/bin/qa"
  assert_rc 1 "rails bin/qa on a failing system test"
  said "bin/qa: a system test failed" "bin/qa passed a failing system test"
  stubbed QA_WARN=1 "$app/bin/qa"
  assert_rc 1 "rails bin/qa on a run that printed a warning"
  said "bin/qa: the run printed a warning" "bin/qa passed a warning"
}

run_tests test_qa_rails
