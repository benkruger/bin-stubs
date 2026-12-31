#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_changed_plants() {
  local app
  committed_app
  outside_src
  printf 'def add(a: int, b: int) -> int:\n    return b + a\n' >"$app/add.py"
  expect_ok leaf ci --changed
  said "bin/ci: [4/4] test ✓" "ci --changed missed a source outside src/"
  said "1 passed" "ci --changed did not run the test for a source outside src/"
}

section_unsafe() {
  committed_app
  unsafe_case uv "uv audit" "Found 1 known vulnerability"
}

run_sections smoke same_checks changed_plants unsafe
