#!/usr/bin/env bash

load seeds

doubling() {
  case "$1" in
    *.ts | *.mts) printf '%s\n' 'export function double(n: number): number {' '  return n > 0 ? n * 2 : 0;' '}' >"$1" ;;
    *) printf '%s\n' 'export function double(n) {' '  return n > 0 ? n * 2 : 0;' '}' >"$1" ;;
  esac
}

doubling_twin() {
  local file="$1" from="$2" lang="$3"
  if [ "$lang" = javascript ]; then
    printf '%s\n' 'import assert from "node:assert/strict";' 'import test from "node:test";' "import { double } from \"$from\";" \
      '' 'test("double", () => {' '  assert.equal(double(1), 2);' '  assert.equal(double(-1), 0);' '});' >"$file"
  else
    printf '%s\n' 'import { expect, test } from "vitest";' "import { double } from \"$from\";" \
      '' 'test("double", () => {' '  expect(double(1)).toBe(2);' '  expect(double(-1)).toBe(0);' '});' >"$file"
  fi
}

holds_sources() {
  local app="$1" lang="$2" count="$3"
  shift 3
  expect_ok leaf "$app" "$lang" test "$@"
  grep -qxF "bin/test: coverage bar held on $count source(s)" "${LAST_LOG}" || die "$lang test $* did not hold $count source(s)"
}

no_twin_for() {
  local app="$1" lang="$2" src="$3" twin="$4"
  shift 4
  expect_fail leaf "$app" "$lang" test "$@"
  grep -qxF "bin/test: no mirrored test for $src → $twin" "${LAST_LOG}" || die "$lang test passed $src, which has no twin"
}
