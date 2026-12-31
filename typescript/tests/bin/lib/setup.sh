#!/usr/bin/env bash

load node

idle_test() {
  printf '%s\n' 'import { expect, test } from "vitest";' '' "test(\"$1\", () => {" "  expect(1).toBe($2);" '});'
}

calling_test() {
  printf '%s\n' "import { expect, test } from \"vitest\";" "import { $1 } from \"$2\";" '' "test(\"$1\", () => {" \
    "  expect($1($3)).toBe($4);" '});'
}

export EXT=ts HELD=typescript
export SOURCE=src/add.ts TWIN=tests/add.test.ts
export LINT=src/unused.ts LINT_BODY='const unused = 1;' LINT_FIND="'unused' is assigned a value but never used"
export EXTRA=src/extra.ts EXTRA_TWIN=tests/extra.test.ts
export EXTRA_BODY=$'export function extra(): number {\n  return 1;\n}'

doubling() { plant "$1" 'export function double(n: number): number {' '  return n > 0 ? n * 2 : 0;' '}'; }

doubling_twin() {
  plant "$1" 'import { expect, test } from "vitest";' "import { double } from \"$2\";" \
    '' 'test("double", () => {' '  expect(double(1)).toBe(2);' '  expect(double(-1)).toBe(0);' '});'
}

leave_out() { plant vitest.config.ts "export default { test: { exclude: [\"node_modules/**\", \"$1\"] } };"; }

set_up_by() { plant vitest.config.ts "export default { test: { setupFiles: [\"./$1\"], coverage: { include: [\"src/add.ts\"] } } };"; }

build_named() { grep -A 1 "$1" "${LAST_LOG}" | grep -q "$2"; }

edit_json() {
  jq "$2" "${app:?}/$1" >"$WORK/edited.json"
  mv "$WORK/edited.json" "$app/$1"
}

incremental_configs() {
  local settings left
  cp "$app/tsconfig.json" "$WORK/incremental.keep"
  for settings in '{ incremental: true }' '{ composite: true }' \
    '{ composite: true, incremental: true, tsBuildInfoFile: "./cache/app.tsbuildinfo" }'; do
    cp "$WORK/incremental.keep" "$app/tsconfig.json"
    edit_json tsconfig.json ".compilerOptions += $settings"
    expect_ok leaf build
    left="$(find "$app" -name node_modules -prune -o -name '*.tsbuildinfo' -print)"
    [ -z "$left" ] || die "${lang:?} build with $settings left $left in the app"
    plant src/typed.ts 'export const typed: number = "text";'
    expect_fail leaf build
    build_named src/typed.ts "not assignable to type 'number'" || die "$lang build with $settings let a type error through"
    rm "$app/src/typed.ts"
  done
  cp "$WORK/incremental.keep" "$app/tsconfig.json"
}
