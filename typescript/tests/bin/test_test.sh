#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_testbar() {
  local app
  committed_app
  changed_scope "$(idle_test idle 1)" "$(cat "$app/$TWIN")"$'\n\ntest("adds again", () => {\n  expect(add(2, 2)).toBe(4);\n});' \
    src/half.ts $'export function half(n: number): number {\n  return n > 0 ? n / 2 : 0;\n}' \
    tests/half.test.ts "$(calling_test half ../src/half 4 2)"
}

section_gap() {
  local app
  committed_app
  coverage_gap $'export function add(a: number, b: number): number {\n  return a > 0 ? a + b : b;\n}' \
    'at 100 functions, 100 lines, [0-9]{1,2}(\.[0-9]+)? branches.*; not covered: line 2'
}

section_sourceless() {
  local app
  committed_app
  rm "$app/$SOURCE" "$app/$TWIN"
  idle_test check 1 >"$app/check.spec.ts"
  expect_fail leaf "test"
  said "bin/test: found no source to hold at 100%" "test passed measuring no source"
}

section_vitest_leaves_out() {
  local app left="bin/test: Vitest never runs tests/later.test.ts; remove the setting that leaves it out"
  committed_app
  plant tests/later.test.ts 'import { test } from "vitest";' '' 'test("later");'
  plant vitest.config.ts 'const kept = { unit: { test: { exclude: ["node_modules/**", "tests/later.test.ts"] } } };' '' 'export default kept.unit;'
  expect_fail leaf "test"
  said "$left" "test passed a run that left a test file out"
  plant vitest.config.ts \
    'export default { test: { projects: ["./vitest.unit.config.ts", { test: { name: "later", include: ["tests/later.test.ts"] } }] } };'
  plant vitest.unit.config.ts 'export default { test: { name: "unit", include: ["tests/**"], exclude: ["tests/later.test.ts"] } };'
  expect_fail leaf "test"
  unsaid "Vitest never runs" "test missed a test file only a second Vitest project runs"
  plant vitest.config.ts 'export default { test: { projects: ["./vitest.unit.config.ts"] } };'
  expect_fail leaf "test"
  said "$left" "test passed a Vitest project that leaves a test file out"
}

section_decoy() {
  local app
  committed_app
  plant src/orphan.ts 'export function orphan(): number {' '  return 1;' '}'
  plant lib/src/orphan.ts 'export function orphan(): number {' '  return 1;' '}'
  idle_test orphan 1 >"$app/tests/orphan.test.ts"
  plant tests/lib/src/orphan.test.ts "$(calling_test orphan ../../../lib/src/orphan "" 1)"
  expect_fail leaf "test"
  said "src/orphan.ts has no coverage row" "test matched a source to another file's coverage row"
}

section_root_sources() {
  local app
  committed_app
  doubling server.ts
  untwinned server.ts tests/server.test.ts
  untwinned server.ts tests/server.test.ts server.ts
  doubling_twin tests/server.test.ts ../server.ts
  holds 2
  holds 1 server.ts
  holds 1 tests/server.test.ts
  perl -ni -e 'print unless /-1/' "$app/tests/server.test.ts"
  expect_fail leaf "test"
  grep -q "^bin/test: server.ts at .* (need 100% each)" "${LAST_LOG}" || die "$lang test passed a root source below the bar"
  doubling_twin tests/server.test.ts ../server.ts
  rm -r "$app/src" "$app/${TWIN:?}"
  holds 1
}

section_strays() {
  local app stray
  committed_app
  stray_paths
  orphan_test tests/ghost.test.ts "$(idle_test ghost 1)"
  idle_test stray 1 >"$app/src/stray.test.ts"
  cp "$app/src/stray.test.ts" "$app/tests/stray.spec.ts"
  for stray in src/stray.test.ts tests/stray.spec.ts; do
    expect_fail leaf "test" "$stray"
    said "bin/test: $stray is not a twin test" "test passed $stray, which is no source's twin"
  done
}

section_uncovered() {
  local app
  committed_app
  set_up_by src/setup.ts
  plant src/setup.ts 'export {};'
  idle_test setup 1 >"$app/tests/setup.test.ts"
  holds 1
  doubling src/double.ts
  doubling_twin tests/double.test.ts ../src/double
  expect_fail leaf "test"
  said "bin/test: src/double.ts has no coverage row (need 100%)" "test passed a source its Vitest config leaves out"
}

run_sections testbar gap sourceless vitest_leaves_out decoy root_sources strays uncovered
