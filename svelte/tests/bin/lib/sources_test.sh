#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

test_sources() {
  say "Svelte pairs each component and script with its test, in tests/ or beside it"
  sources_case svelte/bin/lib/sources.sh "src/a/B.svelte tests/a/B.test.js" "src/C.svelte src/C.test.ts" \
    "src/d.svelte.js tests/d.svelte.test.js" "src/f.ts src/f.spec.ts" "lib/g.js tests/lib/g.test.js"
}

kinds_of() {
  git init -q "$1"
  bash -c 'cd "$1" || exit; . "$2"; shift 2; for path in "$@"; do
    if is_test "$path"; then echo "$path test"; elif is_source "$path"; then echo "$path source"; else echo "$path neither"; fi; done' _ "$@"
}

test_file_kinds() {
  say "Svelte tells a test from a source by its name"
  assert_eq "$(kinds_of "$WORK/kinds" "$BIN_STUBS/svelte/bin/lib/sources.sh" src/a.spec.ts src/a.d.ts src/a.ts)" \
    $'src/a.spec.ts test\nsrc/a.d.ts neither\nsrc/a.ts source' "Svelte's kinds"
}

section_source_rules() {
  local app
  committed_app
  component src/lib/List.svelte "let { items } = \$props();" \
    $'{#each items as item (item)}\n  <p>{item}</p>\n{:else}\n  <p>None</p>\n{/each}'
  component_test src/lib/List.test.js List ./List.svelte ', { items: ["one"] }' one
  printf '%s\n' '' 'test("empty", () => {' '  render(List, { items: [] });' '  expect(screen.getByText("None")).toBeTruthy();' '});' \
    >>"$app/src/lib/List.test.js"
  plant src/lib/counter.svelte.js 'export function counter() {' "  let n = \$state(0);" '  return {' '    up() {' '      n += 1;' \
    '      return n;' '    },' '  };' '}'
  plant tests/lib/counter.svelte.test.js 'import { expect, test } from "vitest";' \
    'import { counter } from "../../src/lib/counter.svelte.js";' '' 'test("counts", () => {' '  expect(counter().up()).toBe(1);' '});'
  plant e2e/home.spec.js 'throw new Error("a Playwright spec ran under Vitest");'
  expect_ok leaf ci --changed
  expect_ok leaf ci --force
  plant src/Add.js 'export function Add() {' '  return 1;' '}'
  expect_fail leaf "test"
  grep -qE "bin/test: tests/Add.test.js is the twin of src/Add\.(js src/Add\.svelte|svelte src/Add\.js)" "${LAST_LOG}" ||
    die "svelte passed a component and a script that share one test"
}

section_typed_sources() {
  local app
  committed_app
  with_typescript
  expect_ok leaf format --fix tsconfig.json
  plant src/lib/half.ts 'export function half(n: number): number {' '  return n / 2;' '}'
  plant tests/lib/half.test.ts "$(calling_test half ../../src/lib/half 4 2)"
  expect_ok leaf ci --force
  rm "$app/tests/lib/half.test.ts"
  expect_fail leaf "test"
  said "no mirrored test for src/lib/half.ts → tests/lib/half.test.ts" "test passed a script with no test"
}

run_sections source_rules typed_sources
run_tests test_sources test_file_kinds
