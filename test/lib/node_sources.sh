#!/usr/bin/env bash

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

setting_twin() {
  local app="$1" lang="$2" setting="$3" twin="$4" from="$5"
  mkdir -p "$app/${twin%/*}"
  doubling "$app/$setting"
  doubling_twin "$app/$twin" "$from" "$lang"
  holds_sources "$app" "$lang" 1 --all
  expect_ok leaf "$app" "$lang" test "$twin"
}

root_settings() {
  local app="$1" lang="$2" name settings ext=js
  [ "$lang" != typescript ] || ext=ts
  settings=(.prettierrc.js app.config.js karma.conf.js vitest.setup.ts vitest-setup.js vitest.workspace.js next-env.d.ts
    gulpfile.js .storybook/main.js packages/ui/vite.config.js knexfile.js webpack.common.js newrelic.js codegen.ts
    dangerfile.ts plopfile.js jest-setup.js jest.polyfills.js packages/ui/webpack.prod.js
    src/setupTests.js src/setupTests.ts packages/ui/src/setupTests.js config/webpack.config.js config/jest.config.cjs
    config/paths.config.mjs config/vite.config.ts packages/ui/config/webpack.config.js)
  mkdir -p "$app/.storybook" "$app/packages/ui/src" "$app/packages/ui/config" "$app/config"
  printf '{ "name": "ui", "private": true }\n' >"$app/packages/ui/package.json"
  for name in "${settings[@]}"; do
    printf 'export {};\n' >"$app/$name"
  done
  holds_sources "$app" "$lang" 1 --all
  setting_twin "$app" "$lang" packages/ui/vite.config.js tests/packages/ui/vite.config.test.js ../../../packages/ui/vite.config.js
  rm -r "$app/.storybook" "$app/packages" "$app/tests/packages"
  for name in "${settings[@]}"; do
    rm -f "$app/$name"
  done
  mkdir -p "$app/src/config"
  for name in config/server src/config/app.config src/lib/setupTests; do
    mkdir -p "$app/${name%/*}"
    [ "$lang" != typescript ] || name="$name.ts"
    [ "$lang" = typescript ] || name="$name.js"
    doubling "$app/$name"
    expect_fail leaf "$app" "$lang" test --all
    grep -q "^bin/test: no mirrored test for $name " "${LAST_LOG}" || die "$lang test took the source $name for a settings file"
    rm "$app/$name"
  done
  rm -r "$app/config" "$app/src/config" "$app/src/lib"
  doubling "$app/src/app.config.$ext"
  no_twin_for "$app" "$lang" "src/app.config.$ext" "tests/app.config.test.$ext" --all
  rm "$app/src/app.config.$ext"
}

vitest_names() {
  (cd "$1" && bash -c 'set -euo pipefail; . "$1"; vitest_setup_files' _ "$BIN_STUBS/bin/lib/setup-files.sh")
}

test_setup_files() {
  say "Vitest names the setup files of its config and of every project"
  local app="$WORK/two words"
  mkdir -p "$app/node_modules/vitest"
  printf '{ "name": "vitest", "exports": { "./node": "./node.js" } }\n' >"$app/node_modules/vitest/package.json"
  printf '%s\n' 'const at = (name) => process.cwd() + "/" + name;' 'exports.createVitest = async () => {' \
    '  console.log("the config talks");' '  return {' '    config: { coverage: {}, setupFiles: [at("setup.ts")], globalSetup: at("boot.ts") },' \
    '    projects: [{ config: { setupFiles: process.env.VITEST ? [at("setup.ts"), at("env.ts")] : [] } }, { config: { setupFiles: [at("src/a b.ts")] } }],' \
    '    close: async () => {},' '  };' '};' >"$app/node_modules/vitest/node.js"
  assert_eq "$(vitest_names "$app")" "" "the setup files of an app with no Vitest config"
  printf 'export default {};\n' >"$app/vite.config.ts"
  assert_eq "$(vitest_names "$app")" "setup.ts
boot.ts
env.ts
src/a b.ts" "the setup files Vitest names"
  printf 'throw new Error("no config");\n' >"$app/node_modules/vitest/node.js"
  assert_eq "$(vitest_names "$app")" "" "the setup files of a config that fails"
}

script_names() {
  jq -n --arg test "$2" '{scripts: {test: $test, unit: "node --test"}}' >"$1/package.json"
  (cd "$1" && bash -c 'set -euo pipefail; . "$1"; script_setup_files' _ "$BIN_STUBS/bin/_javascript/lib/mocha.sh")
}

test_script_setup_files() {
  say "a test script names its setup files with the words it gives each runner"
  local app="$WORK/two words/app" script
  mkdir -p "$app/hooks" "$WORK/two words/node_modules/.bin"
  touch "$app/boot.js" "$app/hooks/index.js"
  assert_eq "$(script_names "$app" "node --test")" "" "the setup files of a plain script"
  for script in "NODE_OPTIONS='--import ./boot.js' node --test" "cross-env NODE_OPTIONS=--require=./boot npm run unit" \
    "export NODE_OPTIONS=\"--no-warnings -r ./boot.js\"; node --test" "node -r './boot' --test 2>&1"; do
    assert_eq "$(script_names "$app" "$script")" "boot.js" "the setup files of $script"
  done
  mocha_stub "$app"
  printf '{ "require": ["./hooks", "tsx"], "file": ["./boot"] }\n' >"$app/mocha.settings"
  assert_eq "$(script_names "$app" "mocha --require ./hooks")" "hooks/index.js
boot.js" "the setup files Mocha loads without an extension"
  printf '%s\n' '#!/usr/bin/env bash' "[ \"\$*\" = \"--config unit.config.js --showConfig\" ] || exit 1" \
    "printf '{ \"configs\": [{ \"setupFiles\": [\"%s/boot.js\"] }] }' \"\$PWD\"" >"$WORK/two words/node_modules/.bin/jest"
  chmod +x "$WORK/two words/node_modules/.bin/jest"
  assert_eq "$(FLOW_CHECKED_APP="$app" FLOW_PACKAGES_HOME="$WORK/two words" script_names "$app" "jest --config unit.config.js")" \
    "boot.js" "the setup files of the config the script gives a workspace's Jest"
}

test_playwright_setup_files() {
  say "Playwright names the files that start and end its run"
  local app
  app="$(new_repo)"
  keep "$app"
  playwright_stub "$app"
  mkdir "$app/e2e/two words"
  touch "$app/e2e/two words/start.js" "$app/end.js" "$app/both.js"
  assert_eq "$(playwright_names "$app")" "" "the setup files of an app with no Playwright config"
  printf '%s\n' 'console.log("a config talks");' \
    'export default { globalSetup: ["./two words/start", "../both.js"], globalTeardown: "../end.js" };' >"$app/e2e/playwright.config.js"
  assert_eq "$(playwright_names "$app")" "e2e/two words/start.js
both.js
end.js" "the setup files Playwright names"
  printf 'throw new Error("no config");\n' >"$app/e2e/playwright.config.js"
  assert_eq "$(playwright_names "$app")" "" "the setup files of a config that fails"
}

playwright_names() {
  (cd "$1" && bash -c 'set -euo pipefail; . "$1/tmp.sh"; . "$1/playwright.sh"; playwright_setup_files' _ "$BIN_STUBS/bin/lib")
}

root_sources() {
  local app="$1" lang="$2" ext=js dir
  [ "$lang" != typescript ] || ext=ts
  doubling "$app/server.$ext"
  no_twin_for "$app" "$lang" "server.$ext" "tests/server.test.$ext" --all
  no_twin_for "$app" "$lang" "server.$ext" "tests/server.test.$ext" "server.$ext"
  doubling_twin "$app/tests/server.test.$ext" "../server.$ext" "$lang"
  holds_sources "$app" "$lang" 2 --all
  holds_sources "$app" "$lang" 1 "server.$ext"
  holds_sources "$app" "$lang" 1 "tests/server.test.$ext"
  grep -v -- "-1" "$app/tests/server.test.$ext" >"$WORK/half"
  cat "$WORK/half" >"$app/tests/server.test.$ext"
  expect_fail leaf "$app" "$lang" test --all
  grep -q "^bin/test: server.$ext at .* (need 100% each)" "${LAST_LOG}" || die "$lang test passed a root source below the bar"
  rm "$app/tests/server.test.$ext"
  if [ "$lang" != typescript ]; then
    doubling_twin "$app/server.test.$ext" "./server.$ext" "$lang"
    holds_sources "$app" "$lang" 2 --all
    holds_sources "$app" "$lang" 1 "server.test.$ext"
    rm "$app/server.test.$ext"
  fi
  doubling_twin "$app/tests/server.test.$ext" "../server.$ext" "$lang"
  mkdir "$WORK/root-only"
  mv "$app/src" "$WORK/root-only/src"
  mkdir "$WORK/root-only/tests"
  for dir in "$app"/tests/*; do
    [ "${dir##*/}" = "server.test.$ext" ] || mv "$dir" "$WORK/root-only/tests/"
  done
  holds_sources "$app" "$lang" 1 --all
  mv "$WORK/root-only/src" "$app/src"
  mv "$WORK/root-only/tests"/* "$app/tests/"
  rm -r "$WORK/root-only"
  rm "$app/server.$ext" "$app/tests/server.test.$ext"
}

section_root_sources() {
  local lang="$1" app
  committed_app
  root_sources "$app" "$lang"
}

section_root_settings() {
  local lang="$1" app
  committed_app
  root_settings "$app" "$lang"
}
