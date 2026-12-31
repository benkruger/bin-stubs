#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate

test_twins() {
  say "an app's test pairs each source with its test, and holds each source to its coverage"
  local app
  gate_repo
  mkdir -p "$app/src" "$app/tests"
  touch "$app/src/one.x" "$app/tests/one.x" "$app/notes.txt"
  gate_script "$app/bin/test" <<'EOF'
. "$here/lib/twins.sh"
is_source() { [[ "$1" == src/*.x ]]; }
is_test() { [[ "$1" == tests/*.x ]]; }
test_for_source() { echo "tests/${1#src/}"; }
source_for_test() { echo "src/${1#tests/}"; }
file_covs() { printf '%s\n' "$ROW"; }
pair_files "$@"
echo "run ${TWINS[*]-}"
hold_rows
end_run 0
EOF
  expect_ok env ROW="3/3 stmts 2/2 branches" "$app/bin/test" src
  assert_eq "$(cat "${LAST_LOG}")" $'run tests/one.x\nbin/test: coverage bar held on 1 source(s)' "a run on a folder"
  expect_ok env ROW="3/3 stmts 2/2 branches" "$app/bin/test" tests/one.x
  assert_eq "$(cat "${LAST_LOG}")" $'run tests/one.x\nbin/test: coverage bar held on 1 source(s)' "a run on a test"
  expect_fail env ROW="3/3 stmts 1/2 branches" "$app/bin/test"
  grep -qxF "bin/test: src/one.x at 3/3 stmts 1/2 branches (need 100/100)" "${LAST_LOG}" || die "a source below the bar was not named"
  expect_fail env ROW=missing "$app/bin/test"
  grep -qxF "bin/test: src/one.x has no coverage row (need 100%)" "${LAST_LOG}" || die "a source no test loads was not named"
  expect_fail "$app/bin/test" notes.txt
  assert_eq "$(cat "${LAST_LOG}")" "bin/test: found no source or test in notes.txt" "a run on a file that is neither"
  touch "$app/src/two.x" "$app/tests/three.x"
  expect_fail env ROW="3/3 stmts 2/2 branches" "$app/bin/test"
  grep -qxF "bin/test: no mirrored test for src/two.x → tests/two.x" "${LAST_LOG}" || die "a source with no test was not named"
  grep -qxF "bin/test: no source for test tests/three.x → src/three.x" "${LAST_LOG}" || die "a test with no source was not named"
  rm -r "$app/src" "$app/tests"
  expect_fail "$app/bin/test"
  assert_eq "$(cat "${LAST_LOG}")" $'run \nbin/test: found no source to hold at 100%' "a run on an app with no source"
}

run_tests test_twins
