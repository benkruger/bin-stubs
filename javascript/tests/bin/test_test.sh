#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_testbar() {
  local app
  committed_app
  changed_scope "$(idle_test idle 1)" "$(cat "$app/$TWIN")"$'\n\ntest("adds again", () => {\n  assert.equal(add(2, 2), 4);\n});' \
    src/half.js $'export function half(n) {\n  return n > 0 ? n / 2 : 0;\n}' \
    tests/half.test.js "$(calling_test half ../src/half.js 4 2)"
}

section_gap() {
  local app
  committed_app
  coverage_gap $'export function add(a, b) {\n  return a > 0 ? a + b : b;\n}' \
    'at 100 functions, 100 lines, [0-9]{1,2}(\.[0-9]+)? branches.*; not covered: line 2'
}

section_unmeasured() {
  local app
  committed_app
  returning src/orphan.js orphan 1
  returning lib/src/orphan.js orphan 1
  idle_test orphan 1 >"$app/tests/orphan.test.js"
  plant tests/lib/src/orphan.test.js "$(calling_test orphan ../../../lib/src/orphan.js "" 1)"
  expect_fail leaf "test"
  said "src/orphan.js has no coverage row" "test matched a source to another file's coverage row"
  put_back
  plant .c8rc.json '{ bad json'
  expect_fail leaf "test"
  said "bin/test: missing coverage-summary.json" "test passed a run c8 wrote no coverage for"
  put_back
  rm "$app/$SOURCE" "$app/$TWIN"
  expect_fail leaf "test"
  said "bin/test: found no source to hold at 100%" "test passed measuring no source"
}

section_mocha() {
  local app
  committed_app
  mocha_stub "$app"
  npm_set scripts.test=mocha
  expect_ok leaf "test"
  plant mocha.settings '{ "grep": "x" }'
  expect_fail leaf "test"
  said "bin/test: Mocha runs with grep, which leaves tests out of the run; remove the setting" \
    "test passed a Mocha config that leaves tests out"
}

section_strays() {
  local app
  committed_app
  stray_paths
  empty_twin 'import "../src/index.js";'
  orphan_test tests/ghost.test.js $'import test from "node:test";\n\ntest("ghost", () => {});'
}

run_sections testbar gap unmeasured mocha strays
