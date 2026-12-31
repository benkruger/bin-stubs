#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_format_plants() {
  committed_app
  expect_ok leaf format --fix src/lib.rs Cargo.toml
  expect_ok leaf format src/lib.rs
}

section_root() {
  local app loose='pub fn tool() -> i32 { return  "text"; }' member name
  root_app
  member="$app/member/src/lib.rs"
  printf '\n[workspace]\nmembers = ["member"]\nexclude = ["tool"]\n' >>"$app/Cargo.toml"
  mkdir -p "$app/member/src" "$app/tool/src"
  add_app "$app/tool" rust
  for name in member tool; do
    printf '[package]\nname = "%s"\nversion = "0.1.0"\nedition = "2021"\n' "$name" >"$app/$name/Cargo.toml"
  done
  printf 'pub fn member() -> i32 {\n    1\n}\n' >"$member"
  printf '%s\n' "$loose" >"$app/tool/src/lib.rs"
  expect_ok leaf dependencies
  expect_ok leaf format --fix
  [ "$(cat "$app/tool/src/lib.rs")" = "$loose" ] || die "a root rust app's format rewrote a sibling app's file"
  expect_ok leaf format
  expect_ok leaf lint
  : >"$app/tool/src/stray.rs"
  expect_ok leaf build
  rm "$app/tool/src/stray.rs"
  printf 'pub fn member() -> i32 { 1 }\n' >"$member"
  expect_fail leaf format
  said "member/src/lib.rs" "a root app's format skipped its workspace member"
  printf 'pub fn member() -> i32 {\n    return 1;\n}\n' >"$member"
  expect_fail leaf lint
  said "member/src/lib.rs" "a root app's lint skipped its workspace member"
  unsaid "tool/src/lib.rs" "a root app's lint checked a sibling app's file"
  printf 'pub fn member() -> i32 {\n    "text"\n}\n' >"$member"
  expect_fail leaf build
  said "member/src/lib.rs" "a root app's build skipped its workspace member"
  unsaid "tool/src/lib.rs" "a root app's build checked a sibling app's file"
}

run_sections root format_plants
