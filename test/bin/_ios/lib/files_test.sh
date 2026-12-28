#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"

test_ios_root_changed() {
  say "a root ios app's changed Swift files leave its sibling apps' out"
  local repo out
  repo="$(new_repo)"
  mkdir -p "$repo/web"
  printf 'let package = 1\n' | tee "$repo/Package.swift" >"$repo/web/web.swift"
  printf '{ "name": "web", "private": true }\n' >"$repo/web/package.json"
  out="$(
    cd "$repo" || exit 1
    # shellcheck source=../../../../bin/lib/files.sh
    . "$BIN_STUBS/bin/lib/files.sh"
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_ios/lib/files.sh"
    list_files swift_file
    printf '%s\n' "${FILES[@]}"
  )"
  assert_eq "$out" "Package.swift" "the changed Swift files of a root ios app"
}

run_tests test_ios_root_changed
