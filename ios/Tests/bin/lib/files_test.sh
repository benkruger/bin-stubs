#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load gate

swift_files() {
  list_files swift_file
  printf '%s\n' "${FILES[@]}"
}

test_ios_root_changed() {
  say "a root ios app's changed Swift files leave its sibling apps' out"
  local repo out
  repo="$(new_repo)"
  mkdir -p "$repo/web"
  printf 'let package = 1\n' | tee "$repo/Package.swift" >"$repo/web/web.swift"
  printf 'web\n' >"$repo/.apps"
  export -f swift_files
  out="$(helper_probe "$repo" ios/bin/lib/files.sh swift_files)"
  assert_eq "$out" "Package.swift" "the changed Swift files of a root ios app"
}

run_tests test_ios_root_changed
