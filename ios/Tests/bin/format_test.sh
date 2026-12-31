#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_format_plants() {
  local repo app named unformatted="bin/format: Tests/AppTests/AddTests.swift is not formatted"
  committed_app
  mkdir -p "$app/App"
  printf 'let  spaced=1\n' >"$app/App/Spaced.swift"
  for named in "" App/Spaced.swift; do
    expect_fail leaf format ${named:+"$named"}
    said "App/Spaced.swift is not formatted" "format ${named:-given nothing} skipped a file outside Sources"
  done
  expect_ok leaf format --fix
  [ "$(cat "$app/App/Spaced.swift")" = "let spaced = 1" ] || die "ios format skipped a file outside Sources"
  rm -r "$app/App"
  printf '{ "version": 1, "indentation": { "spaces": 8 } }\n' >"$repo/.swift-format"
  expect_fail leaf format
  said "$unformatted" "format ignored the repo's .swift-format"
  mv "$repo/.swift-format" "$app/Tests/.swift-format"
  expect_fail leaf format
  said "$unformatted" "format ignored a .swift-format inside the app"
  put_back
  printf 'public func broken( {\n' >"$app/Sources/App/Broken.swift"
  expect_fail leaf format
  grep -q "Sources/App/Broken.swift:1:.* error: " "${LAST_LOG}" || die "ios format passed a file swift-format cannot parse"
}

section_root() {
  root_app
  root_steps Sources/App swift 'let  spaced=1' 'let Bad_Name = 1' 'let wrong: Int = "text"'
}

run_sections root format_plants
