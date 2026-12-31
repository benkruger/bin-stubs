#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_left_out() {
  local app
  committed_app
  doubling "src/double.$EXT"
  doubling_twin "tests/double.test.$EXT" "../src/double"
  save_all "a second source"
  leave_out "tests/double.test.$EXT"
  both_catch "a test a setting leaves out" test \
    "Vitest never runs tests/double\.test\.$EXT; remove the setting that leaves it out"
}

section_warnings() {
  local app
  committed_app
  printf '%s\n' '' 'test("warns", () => {' '  Reflect.get(globalThis, "process").emitWarning("the call is slow");' '});' >>"$app/$TWIN"
  expect_fail leaf_only test ci --force
  said "step 'test' printed a warning" "ci passed a test that warned"
  npm_set "scripts.build=echo npm warn planted"
  expect_fail leaf_only build ci --force
  said "step 'build' printed a warning" "ci passed a build that printed a warning"
}

run_sections smoke same_checks left_out warnings changed_lint twinless deleted
