#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

test_ci_flags() {
  say "bin/ci hands the dispatcher the flags it lists, and refuses any other"
  local dir="$WORK/flags" flag words
  saying "$dir/_dispatch" 'printf "dispatch %s\n" "$*"'
  cp "$BIN_STUBS/bin/ci" "$dir/ci"
  expect_ok "$dir/ci" --help
  cp "${LAST_LOG}" "$WORK/help"
  for flag in --lint --build --test --changed --force "--format --fix"; do
    read -r -a words <<<"$flag"
    grep -qF "bin/ci $flag " "$WORK/help" || die "bin/ci --help does not show $flag"
    expect_ok "$dir/ci" "${words[@]}" "two words"
    assert_eq "$(cat "${LAST_LOG}")" "dispatch ci $flag two words" "what bin/ci $flag ran"
  done
  run_log "$dir/ci" --al
  assert_rc 2 "bin/ci with a flag it does not take"
  assert_eq "$(cat "${LAST_LOG}")" "bin/ci: unknown flag: --al; bin/ci --help lists them" "what bin/ci said"
  run_log "$dir/ci" --fix
  assert_rc 2 "bin/ci --fix alone"
}

run_tests test_ci_flags
