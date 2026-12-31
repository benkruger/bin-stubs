#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

test_rust_offline_lint() { offline lint; }

section_lint_plants() {
  committed_app
  add_member '#[must_use]' 'pub fn twice(n: i32) -> i32 {' '    return n * 2;' '}'
  expect_fail leaf lint
  said "needless_return" "lint skipped a workspace member"
  put_back
  expect_ok leaf lint src/lib.rs Cargo.toml
}

run_sections lint_plants changed_lint deleted_note refusals fresh
run_tests test_rust_offline_lint
