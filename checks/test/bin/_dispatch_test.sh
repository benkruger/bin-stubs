#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load knobs stopping

shell_repo() {
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  shell_app "$repo/a"
  shell_app "$repo/b"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m apps
}

rows() { summary | awk '$2 == ":" { printf "%s=%s ", $1, $3 }'; }

test_rows() {
  say "bin/ci prints a line for each app .apps lists, and skips one until its files change, in any worktree"
  local repo tree="$WORK/tree"
  shell_repo
  expect_ok "$repo/bin/ci"
  assert_eq "$(rows)" "checks=PASS a=PASS b=PASS bin/ci=PASSED " "the first run"
  grep -qE '^  a +: PASS \([0-9]+m[0-9]{2}s\)$' "${LAST_LOG}" || die "the summary did not time an app"
  expect_ok "$repo/bin/ci"
  assert_eq "$(rows)" "checks=PASS a=SKIP b=SKIP bin/ci=PASSED " "a run with nothing changed"
  expect_ok "$repo/bin/ci" --force
  assert_eq "$(rows)" "checks=PASS a=PASS b=PASS bin/ci=PASSED " "a run with --force"
  printf 'true\n' >>"$repo/a/test/run"
  expect_ok "$repo/bin/ci"
  assert_eq "$(rows)" "checks=PASS a=PASS b=SKIP bin/ci=PASSED " "a run after an edit in one app"
  git -C "$repo" commit -q -a -m edit
  git -C "$repo" worktree add -q -b side "$tree"
  expect_ok "$tree/bin/ci"
  assert_eq "$(rows)" "checks=PASS a=SKIP b=SKIP bin/ci=PASSED " "a run in a worktree on the same files"
  printf 'echo "a is red"\nfalse\n' >>"$repo/a/test/run"
  expect_fail "$repo/bin/ci"
  assert_eq "$(rows)" "checks=PASS a=FAIL b=SKIP bin/ci=FAILED " "a run with a failing app"
  grep -qx "a is red" "${LAST_LOG}" || die "bin/ci did not print what a failing app said"
}

said_args() {
  saying "$1" "echo \"$2 got: \$*\" >>\"\$ASKED\"" 'echo ran'
}

asked() {
  : >"$ASKED"
  expect_ok "$repo/bin/ci" "$@"
  LC_ALL=C sort "$ASKED" | tr '\n' '|'
}

test_names() {
  say "bin/ci sends flags to every app, a named app's to it alone, and a named file to the app that owns it and to checks"
  local repo
  shell_repo
  add_app "$repo" shell
  said_args "$repo/a/bin/ci" a
  said_args "$repo/b/bin/ci" b
  said_args "$repo/bin/_root/ci" top
  said_args "$repo/checks/bin/ci" checks
  printf 'one\n' | tee "$repo/a/file" >"$repo/file"
  export ASKED="$WORK/asked"
  assert_eq "$(asked --lint)" "a got: --lint|b got: --lint|checks got: --lint|top got: --lint|" "bin/ci --lint"
  assert_eq "$(asked --test a/)" "a got: --test|" "bin/ci --test on one app"
  assert_eq "$(asked .)" "top got: |" "bin/ci on the app at the top"
  assert_eq "$(asked --lint a/file file)" "a got: --lint file|checks got: --lint a/file file|top got: --lint file|" "bin/ci --lint on two files"
  unset ASKED
  expect_fail "$repo/bin/ci" a/gone
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: no such app or file: a/gone" "bin/ci on a file that is not there"
  printf 'a\n' >"$repo/.apps"
  expect_fail "$repo/bin/ci" file
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: .apps lists no app to run" "bin/ci on a file no app owns"
}

test_changed() {
  say "bin/ci --changed checks the changed files of each app, and saves nothing"
  local repo saved
  shell_repo
  add_app "$repo" shell
  saying "$repo/test/run" 'echo "ran top"'
  git -C "$repo" add -A
  git -C "$repo" commit -q -m top
  expect_ok "$repo/bin/ci" --changed
  assert_eq "$(rows)" "checks=PASS a=SKIP b=SKIP .=SKIP bin/ci=PASSED " "a run with nothing changed"
  saved="$(passes_of "$repo")"
  printf 'true\n' >>"$repo/a/test/run"
  expect_ok "$repo/bin/ci" --changed
  assert_eq "$(rows)" "checks=PASS a=PASS b=SKIP .=SKIP bin/ci=PASSED " "a run after an edit in one app"
  printf 'true\n' >>"$repo/test/run"
  expect_ok "$repo/bin/ci" --changed
  assert_eq "$(rows)" "checks=PASS a=PASS b=SKIP .=PASS bin/ci=PASSED " "a run after an edit outside every app's folder"
  assert_eq "$(passes_of "$repo")" "$saved" "what bin/ci --changed saved"
}

test_missing_script() {
  say "bin/ci fails when an app .apps lists has no ci, says when a pass was not saved, and bin/dependencies runs the app it is given"
  local repo
  shell_repo
  expect_ok "$repo/bin/dependencies" a
  assert_eq "$(rows)" "a=PASS bin/dependencies=PASSED " "bin/dependencies on one app"
  saying "$repo/b/bin/ci" 'echo "b is green, no sentinel: a file changed"'
  expect_ok "$repo/bin/ci" b
  grep -qx "b is green, no sentinel: a file changed" "${LAST_LOG}" || die "bin/ci did not say an app that passed saved nothing"
  rm "$repo/b/bin/ci"
  expect_fail "$repo/bin/ci"
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: .apps lists b, and b/bin/ci is missing or not executable" "what bin/ci said"
}

test_interrupt() {
  say "Ctrl-C stops every process the dispatcher started"
  local repo app home="$WORK/stop/home"
  shell_repo
  for app in a b checks; do
    slow_to_stop "$repo/$app/bin/ci"
  done
  mkdir -p "$home"
  stopped_clean "bin/ci" INT "$home" 9 env TMPDIR="$home" BIN_KNOB_APPS=3 "$repo/bin/ci"
}

test_progress() {
  mac_only test_progress || return 0
  say "on a terminal the dispatcher shows each app waiting, then its steps as they end, then its result"
  local repo row
  shell_repo
  saying "$repo/checks/bin/ci"
  saying "$repo/a/bin/lint" 'echo "a is red"' 'exit 1'
  saying "$repo/a/bin/test" 'sleep 3'
  saying "$repo/b/bin/ci" 'sleep 2' 'echo ran'
  expect_fail script -q /dev/null env BIN_KNOB_APPS=1 "$repo/bin/ci"
  for row in 'checks +: SKIP \(0m0[0-9]s\)' 'a +: format ✓  lint ✗  build ✓  test  audit ✓  \(0m0[0-9]s\)' 'b +: waiting' \
    'a +: FAIL \(0m0[0-9]s\)' 'b +: running  \(0m0[0-9]s\)' 'bin/ci +: 2 of 3 done \(0m[0-9]{2}s\)'; do
    grep -qE "^.*  $row" "${LAST_LOG}" || die "the table never showed: $row"
  done
}

test_knob_apps() {
  say "the dispatcher takes apps at once from its knob"
  local repo id app
  shell_repo
  export RUNNING="$WORK/running"
  mkdir "$RUNNING"
  for app in a b checks; do
    counting_tool "$repo/$app/bin/ci"
  done
  expect_ok env BIN_KNOB_APPS=1 "$repo/bin/ci"
  assert_eq "$(most_at_once)" 1 "the most apps at once with the knob at 1"
  id="$("$repo/bin/_ci-timeout" --machine)"
  printf '%s apps=2\n' "$id" >"$repo/.ci-knobs"
  rm "$RUNNING.counts"
  expect_ok untuned "$repo/bin/ci"
  assert_eq "$(most_at_once)" 2 "the most apps at once with 2 saved for this computer"
  rm "$RUNNING.counts"
  expect_ok env BIN_KNOB_APPS=1 "$repo/bin/ci"
  assert_eq "$(most_at_once)" 1 "the most apps at once with 2 saved and 1 set in the environment"
  rm "$repo/.ci-knobs" "$RUNNING.counts"
  answering "$WORK/two-cpus" getconf _NPROCESSORS_ONLN "echo 2"
  expect_ok on_cpus "$WORK/two-cpus" "$repo/bin/ci"
  assert_eq "$(most_at_once)" 1 "the most apps at once on two cores with nothing saved"
  unset RUNNING
}

run_tests test_rows test_names test_changed test_missing_script test_interrupt test_progress test_knob_apps
