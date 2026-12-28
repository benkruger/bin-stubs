#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load seeds

test_check_scripts() {
  say "a repo's own check passes with bin/ci and fails it"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" shell
  mkdir -p "$repo/checks"
  cat >"$repo/checks/probe" <<EOF
#!/usr/bin/env bash
set -euo pipefail
revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)
[[ "\$(date +%F)" < "\$revisit" ]]
[ ! -e "\${PROBE_FILE:?}" ]
EOF
  chmod +x "$repo/checks/probe"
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
  mkdir -p "$repo/tests"
  cat >"$repo/tests/run" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
chmod +x "$(dirname "$0")/../notes"
EOF
  chmod +x "$repo/tests/run"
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
  local repo sum
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/shell"
  seed_shell "$repo/shell"
  expect_ok "$repo/bin/format"
  expect_fail "$repo/bin/ci"
  grep -q "root-suite: no executable tests/run" "${LAST_LOG}" || die "bin/ci passed a repo with no tests/run"
  sum="$(summary)"
  assert_eq "$(row_of suite "$sum")" "FAIL" "the suite with no tests/run"
  expect_fail "$repo/bin/ci" --changed
  grep -q "root-suite: no executable tests/run" "${LAST_LOG}" || die "bin/ci --changed passed a repo with no tests/run"
}

test_root_check() {
  say "bin/_root-tests checks/<name> runs that one check"
  local repo soon
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  printf '%s\n' '#!/usr/bin/env bash' "echo suite >\"$repo/suite.ran\"" >"$repo/tests/run"
  mkdir -p "$repo/checks"
  soon="revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)"
  printf '%s\n' '#!/usr/bin/env bash' "$soon" 'echo passing-check-ran' >"$repo/checks/pass"
  printf '%s\n' '#!/usr/bin/env bash' "$soon" 'echo failing-check-ran' 'exit 1' >"$repo/checks/fail"
  chmod +x "$repo/checks/pass" "$repo/checks/fail"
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
  printf '%s\n' '#!/usr/bin/env bash' 'revisit=2099-01-01' >"$repo/checks/far"
  printf '%s\n' '#!/usr/bin/env bash' 'echo undated' >"$repo/checks/undated"
  chmod +x "$repo/checks/far" "$repo/checks/undated"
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
  printf '%s\n' '#!/usr/bin/env bash' 'revisit=2026-01-01' 'exit 1' >"$repo/checks/stale"
  chmod +x "$repo/checks/stale"
  mkdir -p "$repo/a/test"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/a/test/run"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_shell/ci"
  chmod +x "$repo/a/test/run" "$repo/bin/_shell/ci"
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
  mkdir -p "$repo/checks" "$repo/tests"
  cat >"$repo/checks/probe" <<EOF
#!/usr/bin/env bash
revisit=$(date -v+30d +%F 2>/dev/null || date -d '+30 days' +%F)
echo check-ran >"$repo/check.ran"
EOF
  cat >"$repo/tests/run" <<EOF
#!/usr/bin/env bash
set -euo pipefail
echo run-ran >"$WORK/run.ran"
EOF
  chmod +x "$repo/checks/probe" "$repo/tests/run"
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
