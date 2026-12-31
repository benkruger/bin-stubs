#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_time_line() {
  mac_only test_time_line || return 0
  say "an app's time file keeps this computer's slowest passing run, and a much slower run fails"
  local host limits row limit took want after none="$WORK/no-id"
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  [ -n "$host" ] || die "this machine gave bin/_ci-timeout no id"
  cd "$(work_repo)" || return
  limits="$WORK/limits"
  for row in "100 125 1 100" "100 120 0 120" "10 15 1 10" "1 5 0 5" "10 3 0 10"; do
    read -r limit took want after <<<"$row"
    printf '000000000000 1\n%s %s\n' "$host" "$limit" >"$limits"
    run_log "$BIN_STUBS/bin/_ci-timeout" app "$limits" "$took"
    assert_rc "$want" "a ${took}s run against a ${limit}s line"
    assert_eq "$("$BIN_STUBS/bin/_ci-timeout" --limit "$limits")" "$after" "the time kept after a ${took}s run against ${limit}s"
    grep -qx "000000000000 1" "$limits" || die "a run changed another computer's line"
  done
  saying "$none/ioreg" 'exit 1'
  expect_ok env PATH="$none:$PATH" "$BIN_STUBS/bin/_ci-timeout" app "$limits" 500
  assert_eq "$("$BIN_STUBS/bin/_ci-timeout" --limit "$limits")" 10 "the time kept after a run on a computer with no id"
  git switch -q main
  expect_ok "$BIN_STUBS/bin/_ci-timeout" app "$limits" 12
  assert_eq "$("$BIN_STUBS/bin/_ci-timeout" --limit "$limits")" 10 "the time kept after a run on main"
}

test_ci_time() {
  mac_only test_ci_time || return 0
  say "bin/ci times an app only when every app ran in full, and a slow app runs again next time"
  local repo host
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  shell_app "$repo/a"
  shell_app "$repo/b"
  saying "$repo/a/bin/build" 'sleep 1.1'
  expect_ok "$repo/bin/ci" a
  [ ! -e "$repo/a/.ci-timeout" ] || die "a run of one app was timed"
  expect_ok "$repo/bin/ci"
  [ ! -e "$repo/b/.ci-timeout" ] || die "a run that skipped an app was timed"
  mv "$repo/b/bin/ci" "$WORK/ci.keep"
  saying "$repo/b/bin/ci" 'echo "bin/ci: not timed: its packages had to be built first"'
  expect_ok "$repo/bin/ci" --force
  [ ! -e "$repo/a/.ci-timeout" ] || die "a run in which an app built its packages was timed"
  mv "$WORK/ci.keep" "$repo/b/bin/ci"
  expect_ok "$repo/bin/ci" --force
  grep -qE "^$host [0-9]+$" "$repo/a/.ci-timeout" || die "a full run did not record an app's time"
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of a "$(summary)")" "SKIP" "an app whose time was just saved"
  saying "$repo/bin/_ci-timeout" 'exit 1'
  expect_fail "$repo/bin/ci" --force
  assert_eq "$(row_of a "$(summary)")" "FAIL" "an app that ran too slowly"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of a "$(summary)")" "FAIL" "the run after a slow one, which kept no sentinel to skip on"
}

run_tests test_time_line test_ci_time
