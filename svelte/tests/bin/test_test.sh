#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_testbar() {
  local app
  committed_app
  coverage_gap \
    $'<script>\n  let { a, b } = $props();\n  const sum = $derived(a + b);\n</script>\n\n{#if a > 0}\n  <p>{sum}</p>\n{:else}\n  <p>None</p>\n{/if}' \
    'src/Add\.svelte at .* [0-9]{1,2}(\.[0-9]+)? branches.*; not covered: line [0-9]+'
}

section_sourceless() {
  local app
  committed_app
  rm "$app/$SOURCE" "$app/$TWIN"
  idle_test check 1 >"$app/check.spec.js"
  expect_fail leaf "test"
  said "bin/test: found no source to hold at 100%" "test passed measuring no source"
}

section_strays() {
  local app
  committed_app
  stray_paths
  orphan_test tests/ghost.test.js "$(idle_test ghost 1)"
}

section_uncovered() {
  local app
  committed_app
  set_up_by src/setup.js
  plant src/setup.js 'export {};'
  idle_test setup 1 >"$app/tests/setup.test.js"
  holds 1
  doubling src/double.js
  doubling_twin tests/double.test.js ../src/double
  expect_fail leaf "test"
  said "bin/test: src/double.js has no coverage row (need 100%)" "test passed a source its Vitest config leaves out"
}

run_sections testbar sourceless strays uncovered
