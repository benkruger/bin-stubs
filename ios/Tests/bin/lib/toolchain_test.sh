#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

test_ios_version() {
  say "iOS's toolchain check keeps the active Xcode's version, so an update counts as a rebuild"
  local stubs="$WORK/xcode-version" app="$WORK/xcode-app"
  mkdir -p "$app"
  printf '26.1\n' >"$app/.xcode-version"
  saying "$stubs/xcodebuild" 'printf "Xcode 26.1.1\nBuild version 17B100\n"'
  assert_eq "$(
    PATH="$stubs:$PATH"
    # shellcheck source=ios/bin/lib/toolchain.sh
    . "$BIN_STUBS/ios/bin/lib/toolchain.sh"
    toolchain_check "$app"
    printf '%s\n' "${TOOLCHAIN_VERSION:-}"
  )" $'Xcode 26.1.1\nBuild version 17B100' "the Xcode version kept"
}

test_ios_toolchain_missing() {
  say "the iOS toolchain check names an Xcode that is not selected"
  local app="$WORK/no-xcode" stubs="$WORK/no-xcode-tools"
  mkdir -p "$app"
  printf '26.1\n' >"$app/.xcode-version"
  saying "$stubs/xcodebuild" 'exit 1'
  PATH="$stubs:$PATH" says "toolchain: Xcode is not selected; .xcode-version pins 26.1 (xcodes select 26.1)" "a computer with no Xcode" \
    toolchain_probe toolchain_check "$app"
}

section_toolchain() {
  committed_app
  wrong_pin .xcode-version
}

run_sections toolchain
run_tests test_ios_version test_ios_toolchain_missing
