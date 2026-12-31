#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

test_sources() {
  say "TypeScript pairs each source with its twin test"
  sources_case typescript/bin/lib/sources.sh "src/a/b.ts tests/a/b.test.ts" "src/c.tsx tests/c.test.tsx" \
    "src/d.js tests/d.test.js" "server.js tests/server.test.ts"
}

section_source_rules() {
  local app
  committed_app
  edit_json tsconfig.json 'del(.compilerOptions.skipLibCheck)'
  plant src/version.d.ts 'export type Version = string;'
  plant src/Button.tsx 'export function button(): string {' '  return "b";' '}'
  plant tests/Button.test.tsx "$(calling_test button ../src/Button "" '"b"')"
  plant lib/twice.ts 'export function twice(n: number): number {' '  return n * 2;' '}'
  plant tests/lib/twice.test.ts "$(calling_test twice ../../lib/twice 2 4)"
  plant e2e/fixtures.ts 'export const baseUrl = "http://127.0.0.1:3000";'
  plant e2e/home.spec.ts 'throw new Error("a Playwright spec ran under Vitest");'
  plant vitest.config.ts 'export default {' '  test: { coverage: { provider: "istanbul" } },' '};'
  plant dist/tests/add.test.js 'throw new Error("stale output test collected by bin/test");'
  plant build/tests/add.test.ts 'throw new Error("stale output test collected by bin/test");'
  expect_ok leaf ci --changed
  expect_ok leaf ci --force
  rm "$app/tests/lib/twice.test.ts"
  plant 'src/say "hi".ts' 'export const said = "hi";'
  expect_fail leaf "test"
  said "no mirrored test for lib/twice.ts" "test let a source outside src/ go untested"
  said 'no mirrored test for src/say "hi".ts' "test skipped a source whose name git quotes"
}

section_named_sources() {
  local app named
  committed_app
  plant vitest.config.ts 'export default {' '  test: { coverage: { thresholds: { 100: true, "src/**": { lines: 100 } } } },' '};'
  plant src/util.ts 'export function one(): number {' '  return 1;' '}' '' 'export function two(): number {' '  return 2;' '}'
  plant src/first.ts 'import { one } from "./util";' '' 'export function first(): number {' '  return one();' '}'
  plant tests/first.test.ts "$(calling_test first ../src/first "" 1)"
  plant tests/util.test.ts 'import { expect, test } from "vitest";' 'import { one, two } from "../src/util";' '' \
    'test("util", () => {' '  expect(one() + two()).toBe(3);' '});'
  holds 1 tests/first.test.ts
  put_back
  plant src/pair.ts 'export function plain(): number {' '  return 1;' '}'
  plant src/pair.tsx 'export function view(): string {' '  return "v";' '}'
  plant tests/pair.test.ts "$(calling_test plain ../src/pair "" 1)"
  plant tests/pair.test.tsx "$(calling_test view ../src/pair.tsx "" '"v"')"
  holds 2 src/pair.ts src/pair.tsx
  put_back
  plant src/gap.ts 'export function used(): number {' '  return 1;' '}' '' 'export function unused(): number {' '  return 2;' '}'
  plant tests/gap.test.ts "$(calling_test used ../src/gap "" 1)"
  for named in tests src; do
    expect_fail leaf "test" "$named"
    said "bin/test: src/gap.ts at" "test given $named/ held none of its sources"
  done
}

section_shared_twin() {
  local app
  committed_app
  plant lib/calc.ts 'export function half(n: number): number {' '  return n > 0 ? n / 2 : 0;' '}'
  plant src/lib/calc.ts 'export function twice(n: number): number {' '  return n * 2;' '}'
  plant tests/lib/calc.test.ts 'import { expect, test } from "vitest";' 'import { half } from "../../lib/calc";' \
    'import { twice } from "../../src/lib/calc";' '' 'test("calc", () => {' '  expect(half(4) + twice(2)).toBe(6);' '});'
  expect_fail leaf_only test ci --changed
  said "bin/test: tests/lib/calc.test.ts is the twin of src/lib/calc.ts lib/calc.ts" "ci --changed passed two sources that share one twin"
}

run_sections source_rules named_sources shared_twin
run_tests test_sources
