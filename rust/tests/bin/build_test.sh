#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_rust_offline_build() { offline build; }

section_build_plants() {
  local app
  committed_app
  add_member '#[must_use]' 'pub fn broken() -> i32 {' '    "x"' '}'
  expect_fail leaf build
  said "mismatched types" "build skipped a workspace member"
  put_back
  printf 'licence = "MIT"\n' >>"$app/Cargo.toml"
  expect_fail leaf build
  said "bin/build: cargo printed a warning (above); a warning fails the gate" "build let cargo's own warning through"
}

run_sections build_plants
run_tests test_rust_offline_build
