#!/usr/bin/env bash

load node

idle_test() {
  printf '%s\n' 'import { expect, test } from "vitest";' '' "test(\"$1\", () => {" "  expect(1).toBe($2);" '});'
}

calling_test() {
  printf '%s\n' "import { expect, test } from \"vitest\";" "import { $1 } from \"$2\";" '' "test(\"$1\", () => {" \
    "  expect($1($3)).toBe($4);" '});'
}

export EXT=js HELD=typescript BROKEN='{#if}'
export SOURCE=src/Add.svelte TWIN=tests/Add.test.js
export LINT=src/Unused.svelte LINT_BODY=$'<script>\n  const unused = 1;\n</script>\n\n<p>Unused</p>'
export LINT_FIND="'unused' is assigned a value but never used"
export EXTRA=src/Extra.svelte EXTRA_TWIN=tests/Extra.test.js EXTRA_BODY='<p>Extra</p>'

doubling() { plant "$1" 'export function double(n) {' '  return n > 0 ? n * 2 : 0;' '}'; }

doubling_twin() {
  plant "$1" 'import { expect, test } from "vitest";' "import { double } from \"$2\";" \
    '' 'test("double", () => {' '  expect(double(1)).toBe(2);' '  expect(double(-1)).toBe(0);' '});'
}

vitest_setting() {
  WANTED="$1" perl -pi -e 's/environment: "jsdom"/$&, $ENV{WANTED}/' "${app:?}/vitest.config.js"
  grep -qF "$1" "$app/vitest.config.js" || die "the Vitest setting $1 did not land"
}

leave_out() { vitest_setting "exclude: [\"node_modules/**\", \"$1\"]"; }

set_up_by() { vitest_setting "setupFiles: [\"./$1\"], coverage: { include: [\"src/Add.svelte\"] }"; }

build_named() { grep -A 1 "$1" "${LAST_LOG}" | grep -q "$2"; }

edit_json() {
  jq "$2" "${app:?}/$1" >"$WORK/edited.json"
  mv "$WORK/edited.json" "$app/$1"
}

component() {
  plant "$1" "<script${4:-}>" "  $2" '</script>' '' "$3"
}

typed_component() { component "$1" "$2" "$3" ' lang="ts"'; }

component_test() {
  local path="$1" name="$2" from="$3" props="$4" text="$5"
  plant "$path" 'import { render, screen } from "@testing-library/svelte";' 'import { expect, test } from "vitest";' \
    "import $name from \"$from\";" '' "test(\"$name\", () => {" "  render($name$props);" \
    "  expect(screen.getByText(\"$text\")).toBeTruthy();" '});'
}

with_typescript() {
  jq -n '{compilerOptions: {strict: true, noEmit: true, module: "esnext", moduleResolution: "bundler", target: "esnext",
    skipLibCheck: true, allowJs: true, types: ["vite/client"]}}' >"$app/tsconfig.json"
  perl -0pi -e 's/from "globals";\n/$&import tseslint from "typescript-eslint";\n/; s/"\*\*\/\*\.js", /$&"**\/*.ts", /;
    s/\[(js\S+) (svelte\S+)\],/[\n      $1\n      tseslint.configs.recommended,\n      $2,\n    ],/;
    s/  \{\n    files: \["\*\*\/\*\.json"/  {\n    files: ["**\/*.svelte"],\n    languageOptions: { parserOptions: { parser: tseslint.parser } },\n  },\n$&/' \
    "$app/eslint.config.js"
  typed_component src/Add.svelte $'let { a, b }: { a: number; b: number } = $props();\n  const sum = $derived(a + b);' '<p>{sum}</p>'
}
