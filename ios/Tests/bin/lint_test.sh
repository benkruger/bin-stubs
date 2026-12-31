#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_lint_plants() {
  local app named
  committed_app
  mkdir -p "$app/App"
  printf 'let Bad_Name = 1\n' >"$app/App/Bad.swift"
  expect_ok leaf lint "$SOURCE"
  for named in "" App/Bad.swift; do
    expect_fail leaf lint ${named:+"$named"}
    said "App/Bad.swift:1:5: error: [AlwaysUseLowerCamelCase]" "lint ${named:-given nothing} let a finding outside Sources through"
  done
  rm -r "$app/App"
  cut_short git '"ls-files "*) kill -INT 0' lint
}

never_installed() {
  printf '%s\n' '// swift-tools-version: 6.0' 'import PackageDescription' '' 'let package = Package(' '    name: "App",' \
    '    dependencies: [.package(url: "https://example.com/dep.git", from: "1.0.0")],' '    targets: [.target(name: "App")]' ')' \
    >"$app/Package.swift"
}

run_sections lint_plants changed_lint deleted_note refusals fresh
