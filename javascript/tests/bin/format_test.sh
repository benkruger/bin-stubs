#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_format_plants() {
  local app
  committed_app
  plant src/broken.js 'export const broken = (;'
  expect_fail leaf format src/broken.js
  said "src/broken.js" "format passed a file Biome cannot parse"
  plant src/loose.js 'export const loose = {a:1}'
  expect_ok leaf lint src/loose.js
  expect_fail leaf format src/loose.js
  plant src/order.js 'import { b } from "./b.js";' 'import { a } from "./a.js";' '' 'export const both = a + b;'
  cp "$app/src/order.js" "$WORK/order.keep"
  expect_fail leaf format src/order.js
  cmp -s "$WORK/order.keep" "$app/src/order.js" || die "$lang format rewrote a file without --fix"
  expect_ok leaf format --fix src/order.js
  expect_ok leaf format src/order.js
}

section_root() {
  local app
  root_app
  root_steps src js 'export const loose = {a:1}' $'const unused = 1;\nexport const kept = 2;' 'export const broken = (;'
  plant web/tests/fail.test.js 'throw new Error("a nested app test ran in the root app");'
  plant .worktrees/feat/tests/fail.test.js 'throw new Error("a worktree test ran in the root app");'
  printf '.worktrees/\n' >>"$app/.gitignore"
  holds 1
}

run_sections root format_plants
