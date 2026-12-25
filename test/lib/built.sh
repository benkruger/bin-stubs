#!/usr/bin/env bash

built_report() {
  (
    PASSES_REPORT_TO="$WORK/report"
    : >"$PASSES_REPORT_TO"
    # shellcheck source=../../bin/lib/built.sh
    . "$BIN_STUBS/bin/lib/built.sh"
    STEP_PIDS=()
    STEP_PIDS+=("$@")
    built_check "$WORK/app/out" "$WORK/app/lock" "$WORK/app/absent"
    built_save
    cat "$PASSES_REPORT_TO"
  )
}

test_built() {
  say "a run knows when its packages were not built yet"
  mkdir -p "$WORK/app"
  printf 'one\n' >"$WORK/app/lock"
  assert_eq "$(built_report 1 2 3 4)" "rebuilt" "a run with no build folder"
  [ ! -e "$WORK/app/out" ] || die "a run made the build folder itself"
  mkdir "$WORK/app/out"
  assert_eq "$(built_report 1 2 "" 4)" "rebuilt" "a run with an empty build folder"
  assert_eq "$(built_report 1 2 3 4)" "rebuilt" "a run after one that skipped a step"
  assert_eq "$(built_report 1 2 3 4)" "" "a run on packages the last one built"
  printf 'two\n' >"$WORK/app/lock"
  assert_eq "$(built_report 1 2 3 4)" "rebuilt" "a run after the lockfile changed"
  assert_eq "$(built_report 1 2 3 4)" "" "the run after that one"
  mkdir "$WORK/other"
  assert_eq "$(cd "$WORK/other" && TOOLCHAIN_VERSION=2 built_report 1 2 3 4)" "rebuilt" "another app that shares the build folder"
  assert_eq "$(built_report 1 2 3 4)" "" "the first app after the other one ran"
}

test_ios_version() {
  say "iOS's toolchain check keeps the active Xcode's version, so an update counts as a rebuild"
  local stubs="$WORK/xcode-version" app="$WORK/xcode-app"
  mkdir -p "$stubs" "$app"
  printf '26.1\n' >"$app/.xcode-version"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "Xcode 26.1.1"' >"$stubs/xcodebuild"
  chmod +x "$stubs/xcodebuild"
  assert_eq "$(
    PATH="$stubs:$PATH"
    # shellcheck source=../../bin/_ios/lib/toolchain.sh
    . "$BIN_STUBS/bin/_ios/lib/toolchain.sh"
    toolchain_check "$app"
    printf '%s\n' "${TOOLCHAIN_VERSION:-}"
  )" "26.1.1" "the Xcode version kept"
}

built_case() {
  local lang="$1" out="$2" repo app host
  host="$("$HERE/../bin/_ci-timeout" --machine)"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  app="$repo/$lang"
  "seed_$lang" "$app"
  expect_ok "$repo/bin/dependencies"
  expect_ok "$repo/bin/format"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m app
  git -C "$repo" switch -q -c work
  expect_ok "$repo/bin/ci"
  grep -qE "^bin/ci: $lang took [0-9]+s, not timed: its packages had to be built first$" "${LAST_LOG}" ||
    die "$lang: the first run was timed"
  [ ! -e "$app/.ci-timeout" ] || die "$lang: a run that built its packages recorded its time"
  printf 'one\n' >"$app/notes.md"
  expect_ok "$repo/bin/ci" "$lang"
  grep -q "^$host alone " "$app/.ci-timeout" || die "$lang: a run on built packages was not recorded"
  printf '%s 1 1\n' "$host" >"$app/.ci-timeout"
  rm -r "${app:?}/$out"
  printf 'two\n' >"$app/notes.md"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 1' >"$repo/bin/_ci-timeout"
  expect_ok "$repo/bin/ci"
  printf 'three\n' >"$app/notes.md"
  expect_fail "$repo/bin/ci"
  assert_eq "$(row_of "$lang" "$(summary)")" "FAIL" "$lang: a slow run on built packages"
}

test_built_rust() {
  mac_only test_built_rust || return 0
  say "bin/ci times a Rust app only when its packages were already built"
  built_case rust target
}

test_built_ios() {
  mac_only test_built_ios || return 0
  say "bin/ci times an iOS app only when its packages were already built"
  built_case ios .build
}
