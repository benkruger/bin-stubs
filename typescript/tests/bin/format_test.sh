#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_root() {
  local app global
  root_app
  plant node_modules/@types/plant/index.d.ts 'declare const plantGlobal: number;'
  plant node_modules/planted/globals.d.ts 'declare const plantedGlobal: number;'
  edit_json tsconfig.json '.compilerOptions.types = ["plant", "planted/globals"]'
  root_steps src ts 'export const loose = {a:1}' $'const unused = 1;\nexport const kept = 2;' \
    'export const wrong: number = "text";'
  plant web/tests/fail.test.ts 'throw new Error("a nested app test ran in the root app");'
  plant .worktrees/feat/tests/fail.test.ts 'throw new Error("a worktree test ran in the root app");'
  printf '.worktrees/\n' >>"$app/.gitignore"
  holds 1
  for global in plantGlobal plantedGlobal; do
    plant src/uses.ts "export const used: number = $global;"
    expect_ok leaf build
  done
  plant src/uses.ts 'export const used: number = missingGlobal;'
  expect_fail leaf build
  grep -q "src/uses.ts.*missingGlobal" "${LAST_LOG}" || die "a root $lang app's build passed a name no type package declares"
  rm "$app/src/uses.ts"
  incremental_configs
}

section_root_folders() {
  local app
  root_app
  add_app "$app/web" "$lang"
  npm_set "scripts.build=find node_modules -maxdepth 2 -name 'bin.*'"
  expect_ok leaf build
  ! grep -q "^node_modules/" "${LAST_LOG}" || die "a root $lang app's build made its scratch folder inside the app"
  mkdir -p "$WORK/leak-tmp/node_modules/@types/leak"
  printf 'declare const leakGlobal: number;\n' >"$WORK/leak-tmp/node_modules/@types/leak/index.d.ts"
  in_run "$WORK/leak-tmp" expect_ok leaf build
  edit_json tsconfig.json 'del(.compilerOptions.types)'
  in_run "$WORK/leak-tmp" expect_ok leaf build
}

run_sections root root_folders
