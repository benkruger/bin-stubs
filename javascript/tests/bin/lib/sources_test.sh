#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

test_sources() {
  say "JavaScript pairs each source with its twin test"
  sources_case javascript/bin/lib/sources.sh "src/a/b.js tests/a/b.test.js" "src/c.mjs tests/c.test.mjs" \
    "lib/d.js lib/test-d.js"
}

section_source_rules() {
  local app
  committed_app
  plant src/mul.js 'export function mul(a, b) {' '  return a * b;' '}'
  plant src/mul.spec.js "$(calling_test mul ./mul.js "2, 3" 6)"
  plant e2e/home.spec.js 'export const target = "http://127.0.0.1:3000";'
  plant e2e/home.test.js 'throw new Error("a Playwright spec ran under node --test");'
  plant tests/helpers.js 'export const two = 2;'
  returning test/helpers.js help 1
  plant tests/test/helpers.test.js "$(calling_test help ../../test/helpers.js "" 1)"
  expect_ok leaf ci --changed
  expect_ok leaf ci --force
  expect_fail leaf "test" tests/helpers.js
  said "bin/test: found no source or test in tests/helpers.js" "test passed a named file that holds no test"
  plant 'src/say "hi".js' 'export const said = "hi";'
  expect_fail leaf "test"
  said 'no mirrored test for src/say "hi".js' "test skipped a source whose name git quotes"
}

section_named_sources() {
  local app named
  committed_app
  jq '.c8 = {"100": true}' "$app/package.json" >"$WORK/package.new"
  mv "$WORK/package.new" "$app/package.json"
  plant src/util.js 'export function one() {' '  return 1;' '}' '' 'export function two() {' '  return 2;' '}'
  plant src/first.js 'import { one } from "./util.js";' '' 'export function first() {' '  return one();' '}'
  plant tests/first.test.js "$(calling_test first ../src/first.js "" 1)"
  plant tests/util.test.js 'import assert from "node:assert/strict";' 'import test from "node:test";' \
    'import { one, two } from "../src/util.js";' '' 'test("util", () => {' '  assert.equal(one() + two(), 3);' '});'
  holds 1 tests/first.test.js
  put_back
  plant src/gap.js 'export function used() {' '  return 1;' '}' '' 'export function unused() {' '  return 2;' '}'
  plant tests/gap.test.js "$(calling_test used ../src/gap.js "" 1)"
  for named in tests src; do
    expect_fail leaf "test" "$named"
    said "bin/test: src/gap.js at" "test given $named/ held none of its sources"
  done
}

section_names() {
  local app
  committed_app
  returning src/ab-test.service.js variant '"b"'
  plant tests/ab-test.service.test.js "$(calling_test variant ../src/ab-test.service.js "" '"b"')"
  holds 1 src/ab-test.service.js
  returning 'src/[slug].js' slug '"s"'
  plant 'tests/[slug].test.js' "$(calling_test slug '../src/[slug].js' "" '"s"')"
  idle_test u 1 >"$app/tests/u.test.js"
  holds 1 'tests/[slug].test.js'
  returning 'src/(.)[slug]/page.js' page '"p"'
  plant 'tests/(.)[slug]/page.test.js' "$(calling_test page '../../src/(.)[slug]/page.js' "" '"p"')"
  holds 1 'src/(.)[slug]/page.js'
}

section_extensions() {
  local app
  committed_app
  returning src/both.js one 1
  returning src/both.mjs two 2
  plant tests/both.test.js 'import assert from "node:assert/strict";' 'import test from "node:test";' \
    'import { one } from "../src/both.js";' 'import { two } from "../src/both.mjs";' '' 'test("both", () => {' \
    '  assert.equal(one() + two(), 3);' '});'
  expect_fail leaf_only test ci --changed
  said "bin/test: tests/both.test.js is the twin of src/both.js src/both.mjs" "ci --changed passed two sources that share one twin"
  put_back
  returning src/same.js one 1
  returning src/same.mjs two 2
  plant tests/same.test.js "$(calling_test one ../src/same.js "" 1)"
  plant tests/same.test.mjs "$(calling_test two ../src/same.mjs "" 2)"
  holds 2 src/same.js src/same.mjs
  put_back
  plant src/legacy.cjs 'module.exports = {' '  one() {' '    return 1;' '  },' '  two() {' '    return 2;' '  },' '};'
  plant tests/legacy.test.js 'import assert from "node:assert/strict";' 'import test from "node:test";' \
    'import legacy from "../src/legacy.cjs";' '' 'test("one", () => {' '  assert.equal(legacy.one(), 1);' '});'
  save_all legacy
  printf '\n' >>"$app/tests/legacy.test.js"
  expect_fail leaf_only test ci --changed
  said "src/legacy.cjs" "a test-only edit did not hold its .cjs source"
}

kinds_of() {
  git init -q "$1"
  bash -c 'cd "$1" || exit; . "$2"; shift 2; for path in "$@"; do
    if is_test "$path"; then echo "$path test"; elif is_source "$path"; then echo "$path source"; else echo "$path neither"; fi; done' _ "$@"
}

test_file_kinds() {
  say "JavaScript tells a test from a source by its name, in every common form"
  assert_eq "$(kinds_of "$WORK/kinds" "$BIN_STUBS/javascript/bin/lib/sources.sh" test-a.js lib/test-a.js tests/a_test.js src/a.js)" \
    $'test-a.js test\nlib/test-a.js test\ntests/a_test.js test\nsrc/a.js source' "JavaScript's kinds"
}

run_sections source_rules named_sources names extensions
run_tests test_sources test_file_kinds
