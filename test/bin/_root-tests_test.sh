#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"
load seeds

test_check_scripts() {
  say "a repo's own check passes with bin/ci and fails it"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" shell
  saying "$repo/checks/probe" 'set -euo pipefail' "revisit=$(date +%F)" "echo \"until \$revisit\"" "[ ! -e \"\${PROBE_FILE:?}\" ]"
  export PROBE_FILE="$WORK/check-probe"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "the guard suite through bin/ci, with a check"
  in_run "$WORK/check-tmp" expect_ok "$repo/tests/run"
  [ -z "$(left_in "$WORK/check-tmp")" ] || die "tests/run with a check left temp files: $(left_in "$WORK/check-tmp")"
  touch "$PROBE_FILE"
  expect_fail "$repo/bin/ci"
  grep -q "checks/probe failed" "${LAST_LOG}" || die "a failing check did not fail bin/ci"
}

test_suite_seal() {
  say "the suite saves the tree it checked, not one its run changed"
  local repo
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  saying "$repo/tests/run" 'set -euo pipefail' "chmod +x \"\$(dirname \"\$0\")/../notes\""
  printf 'notes\n' >"$repo/notes"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "suite"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "the suite's first run"
  [ -x "$repo/notes" ] || die "the suite did not change notes during its run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "a suite whose run changed a file"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "SKIP" "a suite that changed nothing"
}

test_suite_missing() {
  say "bin/ci and bin/ci --changed fail a repo with no suite"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/shell"
  seed_shell "$repo/shell"
  expect_ok "$repo/bin/format"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "the suite with no tests/run"
  expect_fail "$repo/bin/ci" --changed
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "the suite with no tests/run, under --changed"
}

test_root_check() {
  say "bin/_root-tests checks/<name> runs that one check"
  local repo soon
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  saying "$repo/tests/run" "echo suite >\"$repo/suite.ran\""
  soon="$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)"
  saying "$repo/checks/pass" "revisit=$soon" 'echo passing-check-ran'
  saying "$repo/checks/fail" "revisit=$(date +%F)" 'echo failing-check-ran' 'exit 1'
  expect_ok "$repo/bin/_root-tests" checks/pass
  grep -qx "passing-check-ran" "${LAST_LOG}" || die "bin/_root-tests did not run the named check"
  grep -q "failing-check-ran" "${LAST_LOG}" && die "bin/_root-tests ran a check it was not named"
  [ ! -e "$repo/suite.ran" ] || die "bin/_root-tests ran tests/run for one check"
  expect_ok "$repo/bin/test" checks/pass
  grep -qx "passing-check-ran" "${LAST_LOG}" || die "bin/test checks/<name> did not run the named check"
  grep -q "failing-check-ran" "${LAST_LOG}" && die "bin/test checks/<name> ran a check it was not named"
  [ ! -e "$repo/suite.ran" ] || die "bin/test checks/<name> ran tests/run"
  expect_fail "$repo/bin/_root-tests" checks/fail
  grep -qx "failing-check-ran" "${LAST_LOG}" || die "bin/_root-tests passed a failing named check"
  rm "$repo/checks/fail"
  saying "$repo/checks/far" 'revisit=2099-01-01'
  saying "$repo/checks/undated" 'echo undated'
  expect_fail "$repo/bin/_root-tests" checks/far
  grep -qx "root-suite: checks/far revisits on 2099-01-01, more than 30 days out" "${LAST_LOG}" ||
    die "bin/_root-tests passed a check dated more than 30 days out"
  expect_fail "$repo/bin/_root-tests"
  grep -qx "root-suite: checks/far revisits on 2099-01-01, more than 30 days out" "${LAST_LOG}" ||
    die "bin/ci passed a check dated more than 30 days out"
  grep -qx "root-suite: checks/undated names no revisit=YYYY-MM-DD date" "${LAST_LOG}" ||
    die "bin/ci passed a check with no revisit date"
  [ ! -e "$repo/suite.ran" ] || die "bin/_root-tests ran tests/run past a misdated check"
  rm "$repo/checks/far" "$repo/checks/undated"
  saying "$repo/checks/stale" 'revisit=2026-01-01' 'exit 1'
  shell_app "$repo/a"
  saying "$repo/bin/_shell/ci" 'exit 0'
  expect_fail "$repo/bin/ci" a
  grep -qx "root-suite: checks/stale failed" "${LAST_LOG}" || die "bin/ci <app> skipped the pin checks"
  assert_eq "$(row_of suite "$(summary)")" "FAIL" "bin/ci <app> with an expired pin check"
  assert_eq "$(row_of a "$(summary)")" "PASS" "the app bin/ci <app> names"
  [ ! -e "$repo/suite.ran" ] || die "bin/ci <app> ran tests/run for the pin checks"
  rm "$repo/checks/stale"
  expect_ok "$repo/bin/ci" a
  grep -qx "passing-check-ran" "${LAST_LOG}" || die "bin/ci <app> did not run a passing pin check"
  assert_eq "$(row_of suite "$(summary)")" "PASS" "bin/ci <app> with passing pin checks"
  [ ! -e "$repo/suite.ran" ] || die "bin/ci <app> ran tests/run for the pin checks"
  return 0
}

test_root_tests_changed() {
  say "bin/_root-tests --changed runs checks and tests/run and writes no sentinel"
  local repo saved
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  saying "$repo/checks/probe" "revisit=$(date +%F)" "echo check-ran >\"$repo/check.ran\""
  saying "$repo/tests/run" 'set -euo pipefail' "echo run-ran >\"$WORK/run.ran\""
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "suite"
  expect_ok "$repo/bin/_root-tests"
  saved="$(passes_of "$repo")"
  grep -qE '^\./suite-[0-9a-f]{64}$' <<<"$saved" || die "bin/_root-tests wrote no sentinel"
  rm -f "$repo/check.ran" "$WORK/run.ran"
  expect_ok "$repo/bin/_root-tests" --changed
  [ -f "$repo/check.ran" ] || die "bin/_root-tests --changed skipped checks/"
  [ -f "$WORK/run.ran" ] || die "bin/_root-tests --changed skipped tests/run"
  assert_eq "$(passes_of "$repo")" "$saved" "bin/_root-tests --changed wrote a sentinel"
}

run_tests test_root_check test_suite_seal test_suite_missing test_root_tests_changed test_check_scripts
