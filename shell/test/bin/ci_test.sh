#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_test_run() {
  local app
  committed_app
  printf 'false\n' >>"$app/test/run"
  save_all "a test/run that fails"
  formatted_edit
  both_catch "what only test/run sees" test "step 'test' failed"
}

section_docs() {
  local app
  committed_app
  printf 'notes\n' >"$app/guide.md"
  save_all guide
  printf '# Guide\n' >"$app/guide.md"
  expect_ok leaf ci --changed
  said "[4/4] test ✓" "ci --changed did not run its steps on a changed document"
  printf '[ "$#" -eq 0 ]\n' >>"$app/test/run"
  expect_ok leaf ci --changed
}

run_sections smoke same_checks test_run docs
