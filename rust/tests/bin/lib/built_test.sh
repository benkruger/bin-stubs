#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"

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

run_tests test_built
