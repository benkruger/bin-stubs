#!/usr/bin/env bash

component() {
  local script="$1" markup="$2"
  [ -z "$script" ] || printf '<script%s>\n  %s\n</script>\n\n' "${3:-}" "$script"
  printf '%s\n' "$markup"
}

component_test() {
  local name="$1" from="$2" props="$3" text="$4"
  printf '%s\n' 'import { render, screen } from "@testing-library/svelte";' 'import { expect, test } from "vitest";' \
    "import $name from \"$from\";" '' "test(\"$name\", () => {" "  render($name$props);" \
    "  expect(screen.getByText(\"$text\")).toBeTruthy();" '});'
}

svelte_build_plants() {
  local app="$1" msg
  expect_ok leaf "$app" svelte build
  cp "$app/package.json" "$WORK/package.keep"
  (cd "$app" && npm pkg set "scripts.build=echo the-build-script-ran && false")
  component "" '<img src="a.png" />' >"$app/src/Picture.svelte"
  expect_fail leaf "$app" svelte build
  grep -qx "the-build-script-ran" "${LAST_LOG}" || die "svelte build skipped the package's build script"
  grep -q "src/Picture.svelte.*a11y_missing_attribute" "${LAST_LOG}" || die "svelte build let a Svelte warning through"
  rm "$app/src/Picture.svelte"
  expect_fail leaf "$app" svelte build
  mv "$WORK/package.keep" "$app/package.json"
  svelte_typescript "$app"
  expect_ok leaf "$app" svelte build
  component 'const n: number = "text";' '<p>{n}</p>' ' lang="ts"' >"$app/src/Typed.svelte"
  printf 'export const typed: number = "text";\n' >"$app/src/typed.ts"
  expect_fail leaf "$app" svelte build
  for msg in src/Typed.svelte src/typed.ts; do
    grep -q "$msg.*not assignable to type 'number'" "${LAST_LOG}" || die "svelte build let a type error in $msg through"
  done
  cp "$app/tsconfig.json" "$WORK/tsconfig.keep"
  jq '.include = ["src/**/*.svelte"] | .exclude = ["src"]' "$WORK/tsconfig.keep" >"$app/tsconfig.json"
  expect_fail leaf "$app" svelte build
  grep -q "src/Typed.svelte.*not assignable to type 'number'" "${LAST_LOG}" || die "svelte let tsconfig leave a component unchecked"
  rm "$app/src/Typed.svelte" "$app/src/typed.ts"
  jq '.compilerOptions += { strict: false, noImplicitAny: false, noCheck: true }' "$WORK/tsconfig.keep" >"$app/tsconfig.json"
  expect_fail leaf "$app" svelte build
  for msg in "strict is not true" "noImplicitAny is false" "noCheck is true"; do
    grep -q "tsconfig turns type checking down: $msg" "${LAST_LOG}" || die "svelte let tsconfig turn type checking down: $msg"
  done
  jq '.extends = "./gone.json"' "$WORK/tsconfig.keep" >"$app/tsconfig.json"
  expect_fail leaf "$app" svelte build
  grep -q "gone.json" "${LAST_LOG}" || die "svelte build did not name the config tsconfig.json is missing"
  svelte_split_config "$app"
  mv "$WORK/tsconfig.keep" "$app/tsconfig.json"
  incremental_configs "$app" svelte
  printf 'export type Version = string;\n' >"$app/src/version.d.ts"
  expect_fail leaf "$app" svelte build
  grep -q "skipLibCheck skips the app's own src/version.d.ts" "${LAST_LOG}" ||
    die "svelte let skipLibCheck skip the app's own declarations"
  rm "$app/src/version.d.ts"
}

svelte_split_config() {
  local app="$1"
  mkdir "$app/node"
  jq '.compilerOptions += { checkJs: true, skipLibCheck: false } | .include = ["src/**/*.js", "src/**/*.ts", "src/**/*.svelte"]' \
    "$WORK/tsconfig.keep" >"$app/tsconfig.app.json"
  jq '.compilerOptions.skipLibCheck = false | .include = ["*.ts", "../src/*.d.ts"]' "$WORK/tsconfig.keep" >"$app/node/tsconfig.json"
  printf 'export const tool = 1;\n' >"$app/node/tool.ts"
  printf 'declare const __BUILD__: string;\n' >"$app/src/env.d.ts"
  component 'const built: string = __BUILD__;' '<p>{built}</p>' ' lang="ts"' >"$app/src/Built.svelte"
  printf '{ "files": [], "references": [{ "path": "./node" }, { "path": "./tsconfig.app.json" }] }\n' >"$app/tsconfig.json"
  expect_ok leaf "$app" svelte build
  printf 'const n = 1;\nexport const shout = () => n.toUpperCase();\n' >"$app/src/shout.js"
  expect_fail leaf "$app" svelte build
  grep -q "src/shout.js.*'toUpperCase' does not exist" "${LAST_LOG}" ||
    die "svelte build let a type error through in a script checkJs covers and nothing imports"
  rm -r "$app/node" "$app/tsconfig.app.json" "$app/src/shout.js" "$app/src/env.d.ts" "$app/src/Built.svelte"
}

svelte_lint_plants() {
  local app="$1"
  echo "plain text" >"$app/notes.txt"
  printf 'a {\n  color: red;\n}\n' >"$app/src/style.css"
  printf '%s\n' '#!/usr/bin/env bash' 'echo deployed' >"$app/deploy"
  component 'const unused = 1;' '<p>Unused</p>' >"$app/src/Unused.svelte"
  data_plants "$app"
  kit_plants "$app" svelte
  expect_fail leaf "$app" svelte ci --force
  kit_checked "$app" svelte
  data_checked "$app" svelte
  grep -q "notes.txt: no formatter (Prettier)" "${LAST_LOG}" || die "svelte let a file with no formatter through"
  grep -qxF "src/style.css: ESLint needs @eslint/css for its recommended rules" "${LAST_LOG}" ||
    die "svelte linted a CSS file without the ESLint plugin its rules need"
  grep -q "'unused' is assigned a value but never used" "${LAST_LOG}" || die "svelte lint stopped at its first failing tool"
  ! grep -q "deploy: no" "${LAST_LOG}" || die "svelte held a bash script to Prettier and ESLint"
  rm "$app/notes.txt" "$app/src/style.css" "$app/deploy" "$app/src/Unused.svelte"
  mv "$app/.prettierrc.json" "$WORK/prettierrc.keep"
  expect_fail leaf "$app" svelte lint src/Add.svelte
  grep -q "src/Add.svelte: no formatter (Prettier)" "${LAST_LOG}" || die "svelte passed a component Prettier has no plugin for"
  mv "$WORK/prettierrc.keep" "$app/.prettierrc.json"
  cp "$app/eslint.config.js" "$WORK/eslint.config.keep"
  perl -0pi -e 's/\]\);\n\z/  { files: ["**\/*.svelte"], rules: { "svelte\/no-at-html-tags": "off", "no-debugger": "off" } },\n]);\n/' \
    "$app/eslint.config.js"
  expect_fail leaf "$app" svelte lint src/Add.svelte
  grep -q "src/Add.svelte: recommended ESLint rules not on: .*no-debugger" "${LAST_LOG}" ||
    die "svelte let a recommended JavaScript rule be off in a component"
  grep -q "src/Add.svelte: recommended ESLint rules not on: .*svelte/no-at-html-tags" "${LAST_LOG}" ||
    die "svelte let a recommended Svelte rule be off"
  cp "$WORK/eslint.config.keep" "$app/eslint.config.js"
  perl -0pi -e 's/\]\);\n\z/  { files: ["src\/**"], processor: { preprocess: () => [], postprocess: () => [] } },\n]);\n/' "$app/eslint.config.js"
  printf 'export const one = 1;\n' >"$app/src/one.js"
  expect_fail leaf "$app" svelte lint src/Add.svelte src/one.js
  for hidden in src/Add.svelte src/one.js; do
    grep -q "$hidden: ESLint runs a processor on it" "${LAST_LOG}" || die "svelte let an ESLint processor hide $hidden"
  done
  rm "$app/src/one.js"
  mv "$WORK/eslint.config.keep" "$app/eslint.config.js"
  html_page "$app" svelte
  script_comments "$app" svelte
  lint_leaves_no_cache "$app" svelte
  svelte_typescript "$app"
  expect_ok leaf "$app" svelte lint --all
  component 'let x: any = 1;' '<p>{x}</p>' ' lang="ts"' >"$app/src/Any.svelte"
  expect_fail leaf "$app" svelte lint src/Any.svelte
  grep -q "no-explicit-any" "${LAST_LOG}" || die "svelte lint ran no TypeScript rule on a TypeScript component"
  cp "$app/eslint.config.js" "$WORK/eslint.config.keep"
  perl -0pi -e 's/      tseslint\.configs\.recommended,\n//' "$app/eslint.config.js"
  expect_fail leaf "$app" svelte lint src/Any.svelte
  grep -q "src/Any.svelte: recommended ESLint rules not on: .*@typescript-eslint/no-explicit-any" "${LAST_LOG}" ||
    die "svelte let the TypeScript rules be off in a TypeScript component"
  mv "$WORK/eslint.config.keep" "$app/eslint.config.js"
  rm "$app/src/Any.svelte"
}

svelte_source_rules() {
  local app="$1"
  mkdir -p "$app/src/lib" "$app/e2e" "$app/tests/lib"
  component "let { items } = \$props();" $'{#each items as item (item)}\n  <p>{item}</p>\n{:else}\n  <p>None</p>\n{/each}' \
    >"$app/src/lib/List.svelte"
  component_test List ./List.svelte ', { items: ["one"] }' one >"$app/src/lib/List.test.js"
  printf '%s\n' '' 'test("empty", () => {' '  render(List, { items: [] });' '  expect(screen.getByText("None")).toBeTruthy();' '});' \
    >>"$app/src/lib/List.test.js"
  printf '%s\n' 'export function counter() {' "  let n = \$state(0);" '  return {' '    up() {' '      n += 1;' \
    '      return n;' '    },' '  };' '}' >"$app/src/lib/counter.svelte.js"
  printf '%s\n' 'import { expect, test } from "vitest";' 'import { counter } from "../../src/lib/counter.svelte.js";' '' \
    'test("counts", () => {' '  expect(counter().up()).toBe(1);' '});' >"$app/tests/lib/counter.svelte.test.js"
  printf 'throw new Error("a Playwright spec ran under Vitest");\n' >"$app/e2e/home.spec.js"
  expect_ok leaf "$app" svelte ci --changed
  expect_ok leaf "$app" svelte ci --force
  printf '%s\n' 'export function Add() {' '  return 1;' '}' >"$app/src/Add.js"
  expect_fail leaf "$app" svelte test --all
  grep -qE "bin/test: tests/Add.test.js is the twin of src/Add\.(js src/Add\.svelte|svelte src/Add\.js)" "${LAST_LOG}" ||
    die "svelte passed a component and a script that share one test"
  rm "$app/src/Add.js"
  svelte_typescript "$app"
  printf '%s\n' 'export function half(n: number): number {' '  return n / 2;' '}' >"$app/src/lib/half.ts"
  printf '%s\n' 'import { expect, test } from "vitest";' 'import { half } from "../../src/lib/half";' '' \
    'test("half", () => {' '  expect(half(4)).toBe(2);' '});' >"$app/tests/lib/half.test.ts"
  expect_ok leaf "$app" svelte ci --force
  rm "$app/tests/lib/half.test.ts"
  expect_fail leaf "$app" svelte test --all
  grep -qF "no mirrored test for src/lib/half.ts → tests/lib/half.test.ts" "${LAST_LOG}" || die "svelte passed a script with no test"
}

svelte_root_types() {
  local app="$1"
  mkdir -p "$app/node_modules/@types/plant"
  printf 'declare const plantGlobal: number;\n' >"$app/node_modules/@types/plant/index.d.ts"
  svelte_typescript "$app"
  jq '.compilerOptions.types += ["plant"]' "$app/tsconfig.json" >"$WORK/tsconfig.plant"
  mv "$WORK/tsconfig.plant" "$app/tsconfig.json"
  component 'const n: number = plantGlobal;' '<p>{n}</p>' ' lang="ts"' >"$app/src/Uses.svelte"
  component 'const n: number = "text";' '<p>{n}</p>' ' lang="ts"' >"$app/web/Wrong.svelte"
  expect_ok leaf "$app" svelte build
  sed 's/plantGlobal/missingGlobal/' "$app/src/Uses.svelte" >"$WORK/uses.plant"
  mv "$WORK/uses.plant" "$app/src/Uses.svelte"
  expect_fail leaf "$app" svelte build
  grep -q "src/Uses.svelte.*missingGlobal" "${LAST_LOG}" || die "a root svelte app's build passed a name no type package declares"
}

svelte_apps() {
  local dir spec want
  dir="$(mktemp -d "$WORK/app.XXXXXX")"
  for spec in 'svelte { "dependencies": { "svelte": "5" } }' 'svelte { "devDependencies": { "svelte": "5" } }' \
    'svelte { "peerDependencies": { "svelte": "5" } }' 'javascript { "devDependencies": { "svelte-check": "4" } }' \
    'javascript { "name": "svelte" }' 'javascript { "dependencies":'; do
    want="${spec%% *}"
    printf '%s\n' "${spec#* }" >"$dir/package.json"
    assert_eq "$(app_language "$dir")" "$want" "the language of an app whose package.json is ${spec#* }"
  done
  printf '{ "devDependencies": { "svelte": "5" } }\n' >"$dir/package.json"
  : >"$dir/tsconfig.json"
  assert_eq "$(app_language "$dir")" svelte "the language of a Svelte app with a tsconfig.json"
}

svelte_inputs_hashed() {
  local repo="$1" probe="$1/bin/_svelte/hashprobe"
  cp "$repo/bin/_typescript/hashprobe" "$probe"
  mkdir -p "$repo/board" "$repo/boardshared"
  printf 'export const one = 1;\n' >"$repo/boardshared/index.js"
  printf 'export default {};\n' >"$repo/svelte.config.js"
  printf '%s\n' '{ "name": "app", "lockfileVersion": 3, "packages": { "": { "name": "app" },' \
    '"node_modules/shared": { "resolved": "../boardshared", "link": true } } }' >"$repo/board/package-lock.json"
  printf '{ "devDependencies": { "svelte": "5" } }\n' >"$repo/board/package.json"
  changes_hash "$repo/board" svelte "$repo/svelte.config.js" || die "a Svelte app's hash missed a change to a svelte.config.js above it"
  changes_hash "$repo/board" svelte "$repo/boardshared/index.js" ||
    die "a Svelte app's hash missed a change to a folder its package-lock.json links"
  mkdir -p "$repo/board/node_modules/.bin"
  cp "$repo/typescript/node_modules/.bin/tsc" "$repo/board/node_modules/.bin/tsc"
  printf '{ "extends": "../config/board" }\n' >"$repo/board/tsconfig.json"
  printf '{ "compilerOptions": { "strict": true } }\n' >"$repo/config/board.json"
  changes_hash "$repo/board" svelte "$repo/config/board.json" || die "a Svelte app's hash missed the tsconfig it extends"
  TSC_LISTS="$repo/boardshared/types.ts"
  printf 'export type One = 1;\n' >"$TSC_LISTS"
  export TSC_LISTS
  changes_hash "$repo/board" svelte "$TSC_LISTS" || die "a Svelte app's hash missed a file tsc reads from outside its folder"
  unset TSC_LISTS
  rm -r "$repo/board" "$repo/boardshared" "$repo/svelte.config.js" "$repo/config/board.json" "$probe"
}

tsconfig_probe() {
  bash -c '. "$1"; "${@:2}"' _ "$BIN_STUBS/bin/lib/tsconfig.sh" "$@" 2>&1
}

test_tsconfig() {
  say "the shared tsconfig checks name what loosens the types and where types are looked up"
  local config="$WORK/shown.json" dir
  printf '{ "compilerOptions": { "strict": true, "skipLibCheck": true } }\n' >"$config"
  assert_eq "$(tsconfig_probe tsconfig_loose "$config")" "" "a strict tsconfig"
  run_log tsconfig_probe skipped_declarations "$config" src/a.ts src/b.d.ts
  assert_rc 1 "an app's own declarations under skipLibCheck"
  assert_eq "$(cat "${LAST_LOG}")" "bin/build: skipLibCheck skips the app's own src/b.d.ts" "what it printed"
  run_log tsconfig_probe skipped_declarations "$config" src/a.ts
  assert_rc 0 "an app with no declarations of its own"
  printf '{ "compilerOptions": { "strictNullChecks": false, "noCheck": true } }\n' >"$config"
  mkdir -p "$WORK/tsc"
  saying "$WORK/tsc/5" 'echo "Version 5.9.3"'
  saying "$WORK/tsc/6" 'echo "Version 6.0.3"'
  assert_eq "$(tsconfig_probe tsconfig_loose "$config" "$WORK/tsc/5")" "$(printf 'bin/build: tsconfig turns type checking down: %s\n' \
    "strict is not true" "strictNullChecks is false" "noCheck is true")" "a loose tsconfig that leaves strict out under TypeScript 5"
  assert_eq "$(tsconfig_probe tsconfig_loose "$config" "$WORK/tsc/6")" "$(printf 'bin/build: tsconfig turns type checking down: %s\n' \
    "strictNullChecks is false" "noCheck is true")" "the same tsconfig under TypeScript 6, where strict is on when left out"
  run_log tsconfig_probe skipped_declarations "$config" src/b.d.ts
  assert_rc 0 "an app's own declarations tsc checks"
  mkdir -p "$WORK/lookup" "$WORK/typed/node_modules/@types/plant"
  dir="$(cd "$WORK/typed" && tsconfig_probe type_lookup_dir "$WORK/lookup")"
  [ -d "$dir/node_modules/@types/plant" ] || die "the type lookup folder does not reach the app's node_modules"
}

svelte_notes() {
  cat >"$1/C.svelte" <<'EOF'
<script module>
  // flagged
  const url = "http://x";
</script>

<script
  lang="ts"
  generics="T extends Map<string, number>"
>
  let { a, items } = $props(); /* flagged */
  const near = `${a} // not`;
</script>

<!-- flagged -->
<!-- flagged where it starts
  and nowhere else
-->
<a href="http://x" title="it's // fine">don't // stop, a < b /* nor this */</a>
<a href=//x.example>plain</a>
{#if a / 2 > 1}
  <button type="button" onclick={() => pick(a) /* flagged */}>{a.replace(/\/\//u, "//")}</button>
{:else if a}
  <p class="big {a ? '//' : `${a}//`}">{@html a}</p>
{/if}
{#each items as item (item)}
  <input value={item} />
  <!-- flagged after an unclosed tag -->
{/each}
<div
  // flagged inside a tag
  class="x"
>
  {a // flagged inside an expression
  }
</div>

<style>
  a {
    background: url(http://x);
    /* flagged */
  }
</style>
EOF
  printf '%s\n' '<p>a</p>' "<!-- svelte-""ignore a11y_missing_attribute -->" '<img src="a.png" />' '<script>' \
    "  // svelte-""ignore state_referenced_locally" '</script>' >"$1/quiet.svelte"
  printf '%s\n' 'export default {' "  compilerOptions: { warning""Filter: () => false }," '};' >"$1/svelte.config.js"
}
