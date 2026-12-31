#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load seeds

built_report() {
  (
    # shellcheck source=rust/bin/lib/built.sh
    . "$BIN_STUBS/rust/bin/lib/built.sh"
    built_check "$WORK/app/out" "$WORK/app/lock" "$WORK/app/absent"
    built_save
  )
}

test_built() {
  say "a run knows when its packages were not built yet"
  local unbuilt="bin/ci: not timed: its packages had to be built first"
  mkdir -p "$WORK/app"
  printf 'one\n' >"$WORK/app/lock"
  assert_eq "$(built_report)" "$unbuilt" "a run with no build folder"
  [ ! -e "$WORK/app/out" ] || die "a run made the build folder itself"
  mkdir "$WORK/app/out"
  assert_eq "$(built_report)" "$unbuilt" "a run with an empty build folder"
  assert_eq "$(built_report)" "" "a run on packages the last one built"
  printf 'two\n' >"$WORK/app/lock"
  assert_eq "$(built_report)" "$unbuilt" "a run after the lockfile changed"
}

test_built_rust() {
  mac_only test_built_rust || return 0
  say "bin/ci times a Rust app only when its packages were already built"
  local repo app host
  host="$("$BIN_STUBS/bin/_ci-timeout" --machine)"
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  app="$repo/rust"
  seed_of rust "$app"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/ci" --format --fix
  expect_ok "$repo/bin/ci"
  [ ! -e "$app/.ci-timeout" ] || die "a run that built its packages recorded its time"
  printf 'one\n' >"$app/notes.md"
  expect_ok "$repo/bin/ci"
  grep -qE "^$host [0-9]+$" "$app/.ci-timeout" || die "a run on built packages was not recorded"
  rm -r "$app/target"
  printf 'two\n' >"$app/notes.md"
  saying "$repo/bin/_ci-timeout" 'exit 1'
  expect_ok "$repo/bin/ci"
  printf 'three\n' >"$app/notes.md"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of rust "$(summary)")" "FAIL" "a slow run on built packages"
}

run_tests test_built test_built_rust
