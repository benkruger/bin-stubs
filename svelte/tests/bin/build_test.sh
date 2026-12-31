#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

section_build_plants() {
  local app
  committed_app
  expect_ok leaf build
  npm_set "scripts.build=echo the-build-script-ran && false"
  plant src/Picture.svelte '<img src="a.png" />'
  expect_fail leaf build
  grep -qx "the-build-script-ran" "${LAST_LOG}" || die "svelte build skipped the package's build script"
  build_named src/Picture.svelte "should have an alt attribute" || die "svelte build let a Svelte warning through"
  rm "$app/src/Picture.svelte"
  expect_fail leaf build
}

section_types() {
  local app msg
  committed_app
  with_typescript
  save_all "typescript"
  expect_ok leaf build
  typed_component src/Typed.svelte 'const n: number = "text";' '<p>{n}</p>'
  plant src/typed.ts 'export const typed: number = "text";'
  edit_json tsconfig.json '.exclude = ["src/Typed.svelte"]'
  expect_fail leaf build
  for msg in src/Typed.svelte src/typed.ts; do
    build_named "$msg" "not assignable to type 'number'" || die "svelte build let a type error in $msg through"
  done
  put_back
  edit_json tsconfig.json '.compilerOptions += { strict: false, noImplicitAny: false }'
  expect_fail leaf build
  for msg in "strict is not true" "noImplicitAny is false"; do
    said "tsconfig turns type checking down: $msg" "build let tsconfig turn type checking down: $msg"
  done
  put_back
  edit_json tsconfig.json '.extends = "./gone.json"'
  expect_fail leaf build
  said "gone.json" "build did not name the config tsconfig.json is missing"
  put_back
  plant src/version.d.ts 'export type Version = string;'
  expect_fail leaf build
  said "skipLibCheck skips the app's own src/version.d.ts" "build let skipLibCheck skip the app's own declarations"
}

section_split_config() {
  local app
  committed_app
  with_typescript
  cp "$app/tsconfig.json" "$app/tsconfig.app.json"
  edit_json tsconfig.app.json \
    '.compilerOptions += { checkJs: true, skipLibCheck: false } | .include = ["src/**/*.js", "src/**/*.ts", "src/**/*.svelte"]'
  mkdir "$app/node"
  mv "$app/tsconfig.json" "$app/node/tsconfig.json"
  edit_json node/tsconfig.json '.compilerOptions.skipLibCheck = false | .include = ["*.ts", "../src/*.d.ts"]'
  plant node/tool.ts 'export const tool = 1;'
  plant src/env.d.ts 'declare const __BUILD__: string;'
  typed_component src/Built.svelte 'const built: string = __BUILD__;' '<p>{built}</p>'
  plant tsconfig.json '{ "files": [], "references": [{ "path": "./node/tsconfig.json" },{ "path": "./tsconfig.app.json" }] }'
  expect_ok leaf build
  plant src/shout.js 'const n = 1;' 'export const shout = () => n.toUpperCase();'
  expect_fail leaf build
  build_named src/shout.js "'toUpperCase' does not exist" ||
    die "svelte build let a type error through in a script checkJs covers and nothing imports"
}

section_incremental() {
  local app settings left
  committed_app
  with_typescript
  cp "$app/tsconfig.json" "$WORK/incremental.keep"
  for settings in '{ incremental: true }' '{ composite: true }' \
    '{ composite: true, incremental: true, tsBuildInfoFile: "./cache/app.tsbuildinfo" }'; do
    cp "$WORK/incremental.keep" "$app/tsconfig.json"
    edit_json tsconfig.json ".compilerOptions += $settings"
    expect_ok leaf build
    left="$(find "$app" -name node_modules -prune -o -name '*.tsbuildinfo' -print)"
    [ -z "$left" ] || die "svelte build with $settings left $left in the app"
    plant src/typed.ts 'export const typed: number = "text";'
    expect_fail leaf build
    build_named src/typed.ts "not assignable to type 'number'" || die "svelte build with $settings let a type error through"
    rm "$app/src/typed.ts"
  done
}

run_sections build_plants types split_config incremental
