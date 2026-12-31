#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load knobs language language_cases seeds twins

meeting_twins() {
  local name
  for name in aa zz; do
    saying "$app/$name" "echo $name"
  done
  saying "$app/test/aa_test.sh" 'set -euo pipefail' "for _ in \$(seq 1 100); do" "  [ ! -e \"$1\" ] || exit 0" \
    '  sleep 0.1' 'done' 'exit 1'
  saying "$app/test/zz_test.sh" 'set -euo pipefail' ": >\"$1\""
}

test_knob_files() {
  say "shell bin/test takes test files at once from its knob"
  local lang=shell app stub="$WORK/one-cpu"
  fresh_app
  fake_cpus "$stub" 1
  meeting_twins "$WORK/last-started"
  expect_ok on_cpus "$stub" BIN_KNOB_FILES=2 "$app/bin/test"
}

test_failing_twin() {
  say "shell bin/test names a test that fails, and runs test/run only for the whole app"
  local lang=shell app
  fresh_app
  saying "$app/one" 'echo one'
  saying "$app/test/one_test.sh" 'echo "one is red"' 'exit 1'
  saying "$app/test/run" 'echo "run ran"'
  expect_fail leaf "$app" "$lang" test one
  assert_eq "$(cat "${LAST_LOG}")" $'one is red\nbin/test: test/one_test.sh failed' "what a failing test printed"
  saying "$app/test/one_test.sh" 'echo "one is green"'
  expect_ok leaf "$app" "$lang" test
  grep -qx "run ran" "${LAST_LOG}" || die "a run of the whole app left test/run out"
}

language_sections shell testbar strays docs
run_tests test_failing_twin test_knob_files
