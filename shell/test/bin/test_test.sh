#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections knobs

test_knob_files() {
  say "shell bin/test takes test files at once from its knob"
  local app stub="$WORK/one-cpu" last="$WORK/last-started" name
  fresh_app
  fake_cpus "$stub" 1
  for name in aa zz; do
    saying "$app/$name" "echo $name"
  done
  saying "$app/test/aa_test.sh" 'set -euo pipefail' "for _ in \$(seq 1 100); do" "  [ ! -e \"$last\" ] || exit 0" \
    '  sleep 0.1' 'done' 'exit 1'
  saying "$app/test/zz_test.sh" 'set -euo pipefail' ": >\"$last\""
  expect_ok on_cpus "$stub" BIN_KNOB_FILES=2 "$app/bin/test"
}

test_failing_twin() {
  say "shell bin/test names a test that fails, and runs test/run only for the whole app"
  local app
  fresh_app
  saying "$app/one" 'echo one'
  saying "$app/test/one_test.sh" 'echo "one is red"' 'exit 1'
  saying "$app/test/run" 'echo "run ran"'
  expect_fail leaf "test" one
  assert_eq "$(cat "${LAST_LOG}")" $'one is red\nbin/test: test/one_test.sh failed' "what a failing test printed"
  saying "$app/test/one_test.sh" 'echo "one is green"'
  expect_ok leaf "test"
  grep -qx "run ran" "${LAST_LOG}" || die "a run of the whole app left test/run out"
}

section_strays() {
  local app
  committed_app
  stray_paths
  orphan_test test/ghost_test.sh $'#!/usr/bin/env bash\nset -euo pipefail'
  saying "$app/tools/go" 'set -euo pipefail' 'echo go'
  saying "$app/test/tools/go_test.sh" 'set -euo pipefail' 'echo go'
  expect_ok leaf "test" tools
  said "bin/test: 1 passed" "test given a folder of scripts did not run their test"
}

run_sections strays
run_tests test_failing_twin test_knob_files
