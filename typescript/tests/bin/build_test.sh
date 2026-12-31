#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

section_build_plants() {
  local app msg
  committed_app
  expect_ok leaf build
  assert_eq "$(find "$app" -mindepth 1 -maxdepth 1 -type d -empty)" "" "the empty folders $lang build left in the app"
  cp "$app/tsconfig.json" "$app/tsconfig.app.json"
  plant tsconfig.json '{ "files": [], "references": [{ "path": "./tsconfig.app.json" }] }'
  expect_fail leaf build
  said "src/add.ts is outside tsconfig's files" "build let a tsconfig that lists no files through"
  put_back
  npm_set "scripts.build=echo the-build-script-ran && false"
  expect_fail leaf build
  grep -qx "the-build-script-ran" "${LAST_LOG}" || die "$lang build skipped the package's failing build script"
  put_back
  edit_json tsconfig.json '.compilerOptions += { strict: false, noImplicitAny: false } | .exclude = ["tests"]'
  expect_fail leaf build
  for msg in "strict is not true" "noImplicitAny is false"; do
    said "tsconfig turns type checking down: $msg" "build let tsconfig turn type checking down: $msg"
  done
  said "tests/add.test.ts is outside tsconfig's files" "build let tsconfig leave a file unchecked"
  put_back
  edit_json tsconfig.json '.extends = "./gone.json"'
  expect_fail leaf build
  said "gone.json" "build did not name the config tsconfig.json is missing"
  put_back
  plant src/typed.ts 'export const typed: number = "text";'
  expect_fail leaf build
  grep -q "src/typed.ts([0-9,]*): error TS2322" "${LAST_LOG}" || die "$lang build let a type error through"
  rm "$app/src/typed.ts"
  plant src/version.d.ts 'export type Version = string;'
  expect_fail leaf build
  said "skipLibCheck skips the app's own src/version.d.ts" "build let skipLibCheck skip the app's own declarations"
}

section_incremental() {
  local app
  committed_app
  incremental_configs
}

section_composite() {
  local app settings before
  committed_app
  cp "$app/tsconfig.json" "$WORK/composite.keep"
  for settings in 'declarationMap: true' 'emitDeclarationOnly: true' 'isolatedDeclarations: true' 'declarationDir: "./types"'; do
    cp "$WORK/composite.keep" "$app/tsconfig.json"
    edit_json tsconfig.json "del(.compilerOptions.noEmit) | .compilerOptions += { composite: true, $settings }"
    before="$(git -C "$app" status --porcelain -uall)"
    expect_ok leaf build
    assert_eq "$(git -C "$app" status --porcelain -uall)" "$before" "what $lang build with composite and $settings leaves in the app"
  done
  plant src/counter.ts 'export const Counter = class {' '  private count = 0;' '  next(): number {' '    this.count += 1;' \
    '    return this.count;' '  }' '};'
  expect_fail leaf build
  said "error TS4094" "build passed a declaration composite cannot write"
}

run_sections build_plants incremental composite
