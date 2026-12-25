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

setup_source() {
  local app="$1" lang="$2" name="$3" ext="${3##*.}" from="../src/$3" measured=0
  [ "$lang" != typescript ] || from="${from%.*}"
  [ "$lang" != javascript ] || measured=1
  doubling "$app/src/$name"
  no_twin_for "$app" "$lang" "src/$name" "tests/${name%.*}.test.$ext" --all
  doubling_twin "$app/tests/${name%.*}.test.$ext" "$from" "$lang"
  holds_sources "$app" "$lang" "$((1 + measured))" --all
  holds_sources "$app" "$lang" "$measured" "src/$name"
  expect_ok leaf "$app" "$lang" ci --changed
  rm "$app/src/$name" "$app/tests/${name%.*}.test.$ext"
}

twin_dropped() {
  local app="$1" lang="$2" twin="$3"
  git -C "$app" add -A .
  git -C "$app" commit -q -m "a settings file with a test"
  rm "$app/$twin"
  expect_ok leaf "$app" "$lang" ci --changed
  git -C "$app" reset -q HEAD~1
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

set_up_by() {
  local app="$1" lang="$2" name
  shift 2
  mkdir -p "$app/test"
  for name in "$@"; do
    printf 'export default () => {};\n' >"$app/$name"
  done
  holds_sources "$app" "$lang" 1 --all
  expect_ok leaf "$app" "$lang" ci --changed
}

runs_tests_with() {
  jq --arg test "$2" '.scripts.test = $test' "$WORK/setup.package" >"$1/package.json"
}

setup_files() {
  local app="$1" lang="$2" ext=js ending=.js config
  if [ "$lang" = typescript ]; then
    ext=ts ending=""
  fi
  cp "$app/package.json" "$WORK/setup.package"
  if [ "$lang" = javascript ]; then
    runs_tests_with "$app" "node --import ./test-setup.js --require=./test/setup.js --test"
    set_up_by "$app" "$lang" test-setup.js test/setup.js
    setting_twin "$app" "$lang" test/setup.js tests/test/setup.test.js ../../test/setup.js
    twin_dropped "$app" "$lang" tests/test/setup.test.js
    rm "$app/test-setup.js" "$app/test/setup.js"
    runs_tests_with "$app" "node --import ./src/boot.js --test"
    setup_source "$app" "$lang" boot.js
    mocha_stub "$app"
    printf 'mocha.settings\n' >>"$app/../.git/info/exclude"
    printf '{ "require": ["./setup.js", "tsx"], "file": ["test/boot.js"] }\n' >"$app/mocha.settings"
    runs_tests_with "$app" "npm run unit --"
    jq '.scripts.unit = "mocha"' "$app/package.json" >"$WORK/setup.unit"
    cp "$WORK/setup.unit" "$app/package.json"
    set_up_by "$app" "$lang" setup.js test/boot.js
    rm -r "$app/setup.js" "$app/test/boot.js" "$app/mocha.settings" "$app/node_modules/mocha" "$app/node_modules/.bin/mocha"
    printf '%s\n' '#!/usr/bin/env bash' "[ \"\$1\" = --showConfig ] || exec node --test \"\$@\"" \
      "printf '{ \"configs\": [{ \"setupFiles\": [\"%s/setup.js\"], \"setupFilesAfterEnv\": [\"%s/test/after.js\"] }], \"globalConfig\": { \"globalSetup\": \"%s/boot.js\" } }' \"\$(pwd -P)\" \"\$(pwd -P)\" \"\$(pwd -P)\"" \
      >"$app/node_modules/.bin/jest"
    chmod +x "$app/node_modules/.bin/jest"
    runs_tests_with "$app" jest
    set_up_by "$app" "$lang" setup.js test/after.js boot.js
    rm "$app/node_modules/.bin/jest" "$app/test/after.js" "$app/boot.js"
    mv "$WORK/setup.package" "$app/package.json"
  else
    config="$app/vitest.config.$ext"
    if [ "$lang" = svelte ]; then
      mv "$config" "$app/base.config.js"
    else
      printf 'export default {};\n' >"$app/base.config.ts"
    fi
    printf '%s\n' 'import { mergeConfig } from "vitest/config";' "import base from \"./base.config$ending\";" '' \
      'export default mergeConfig(base, {' '  test: {' "    globalSetup: \"./boot.$ext\"," \
      "    setupFiles: [\"./test-setup.$ext\", \"test/setup.$ext\"]," '  },' '});' >"$config"
    set_up_by "$app" "$lang" "boot.$ext" "test-setup.$ext" "test/setup.$ext"
    setting_twin "$app" "$lang" "test/setup.$ext" "tests/test/setup.test.$ext" "../../test/setup$ending"
    twin_dropped "$app" "$lang" "tests/test/setup.test.$ext"
    rm "$app/boot.$ext" "$app/test-setup.$ext" "$app/test/setup.$ext"
    printf '%s\n' 'import { mergeConfig } from "vitest/config";' "import base from \"./base.config$ending\";" '' \
      "export default mergeConfig(base, { test: { setupFiles: [\"./src/boot.$ext\"] } });" >"$config"
    setup_source "$app" "$lang" "boot.$ext"
    printf '%s\n' 'import { mergeConfig } from "vitest/config";' "import base from \"./base.config$ending\";" '' \
      'export default mergeConfig(base, {' '  test: {' \
      "    projects: [{ extends: true, test: { setupFiles: \"./setup.$ext\" } }]," '  },' '});' >"$config"
    set_up_by "$app" "$lang" "setup.$ext"
    printf '%s\n' 'import { mergeConfig } from "vitest/config";' "import base from \"./base.config$ending\";" '' \
      'export default mergeConfig(base, {' '  test: {' \
      '    coverage: { include: ["src/**", "lib/**"] },' '  },' '});' >"$config"
    doubling "$app/server.$ext"
    doubling_twin "$app/tests/server.test.$ext" "../server$ending" "$lang"
    expect_fail leaf "$app" "$lang" test --all
    grep -qxF "bin/test: server.$ext has no coverage row (need 100%); check coverage.include (src/**, lib/**) in the app's Vitest config" \
      "${LAST_LOG}" || die "$lang test did not name the setting that leaves server.$ext out"
    rm "$app/server.$ext" "$app/tests/server.test.$ext"
    rm "$config" "$app/base.config.$ext"
    git -C "$app" checkout -q -- .
  fi
}

playwright_setup() {
  local app="$1" lang="$2" ext=js
  [ "$lang" != typescript ] || ext=ts
  printf 'export default () => {};\n' >"$app/setup.$ext"
  no_twin_for "$app" "$lang" "setup.$ext" "tests/setup.test.$ext" --all
  playwright_stub "$app"
  playwright_lists "$app" own 30000 0
  playwright_lists "$app" all 30000 0
  printf 'export default { globalSetup: "./setup.%s" };\n' "$ext" >"$app/playwright.config.js"
  set_up_by "$app" "$lang" "setup.$ext"
  rm -r "$app/node_modules/.bin/playwright" "$app"/node_modules/pw-* "$app/playwright.config.js" "$app/e2e"
  rm -r "$app/setup.$ext" "$app/test"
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

script_sources() {
  local app="$1" lang="$2" twin
  doubling "$app/src/legacy.js"
  no_twin_for "$app" "$lang" src/legacy.js tests/legacy.test.js --all
  no_twin_for "$app" "$lang" src/legacy.js tests/legacy.test.js src/legacy.js
  for twin in tests/legacy.test.js tests/legacy.test.ts; do
    doubling_twin "$app/$twin" ../src/legacy.js "$lang"
    holds_sources "$app" "$lang" 2 --all
    holds_sources "$app" "$lang" 1 "$twin"
    rm "$app/$twin"
  done
  rm "$app/src/legacy.js"
  idle_test check 1 >"$app/src/add.test.js"
  expect_fail leaf "$app" "$lang" test --all
  grep -qF "src/add.test.js is not a twin test (tests/<path>.test.<ext>)" "${LAST_LOG}" ||
    die "$lang test took src/add.test.js for a twin"
  rm "$app/src/add.test.js"
  mv "$app/tests/add.test.ts" "$app/tests/add.test.js"
  holds_sources "$app" "$lang" 1 --all
  mv "$app/tests/add.test.js" "$app/tests/add.test.ts"
}

test_named_sources() {
  local app="$1" name names=(ab-test cd_test)
  for name in "${names[@]}"; do
    doubling "$app/src/$name.js"
    no_twin_for "$app" javascript "src/$name.js" "tests/$name.test.js" --all
    doubling_twin "$app/tests/$name.test.js" "../src/$name.js" javascript
    holds_sources "$app" javascript 1 "src/$name.js"
    holds_sources "$app" javascript 1 "tests/$name.test.js"
  done
  holds_sources "$app" javascript 3 --all
  for name in "${names[@]}"; do
    rm "$app/src/$name.js" "$app/tests/$name.test.js"
  done
}

linked_sources() {
  local app="$1" lang="$2" ext=js ending=.js name
  if [ "$lang" = typescript ]; then
    ext=ts ending=""
  fi
  doubling "$app/src/real.$ext"
  doubling_twin "$app/tests/real.test.$ext" "../src/real$ending" "$lang"
  mkdir "$app/src/old"
  ln -s "real.$ext" "$app/src/alias.$ext"
  ln -s "../alias.$ext" "$app/src/old/name.$ext"
  holds_sources "$app" "$lang" 2 --all
  holds_sources "$app" "$lang" 1
  expect_ok leaf "$app" "$lang" ci --changed
  doubling_twin "$app/tests/alias.test.$ext" "../src/alias$ending" "$lang"
  for name in --all "tests/alias.test.$ext"; do
    expect_fail leaf "$app" "$lang" test "$name"
    grep -q "^bin/test: no source for test tests/alias.test.$ext" "${LAST_LOG}" || die "$lang test took a link's twin"
  done
  rm "$app/tests/alias.test.$ext"
  doubling "$app/../outside.$ext"
  doubling "$app/src/ignored.$ext"
  printf 'src/ignored.%s\n' "$ext" >"$app/.gitignore"
  for name in "../../outside.$ext" "ignored.$ext"; do
    ln -s "$name" "$app/src/shared.$ext"
    no_twin_for "$app" "$lang" "src/shared.$ext" "tests/shared.test.$ext" --all
    expect_fail leaf "$app" "$lang" ci --changed
    grep -q "no mirrored test for src/shared.$ext" "${LAST_LOG}" || die "$lang ci --changed passed a link out of the app"
    doubling_twin "$app/tests/shared.test.$ext" "../src/shared$ending" "$lang"
    expect_fail leaf "$app" "$lang" test --all
    grep -q "^bin/test: src/shared.$ext links to a file bin/test does not measure in this app" "${LAST_LOG}" ||
      die "$lang test did not name the link it cannot measure"
    rm "$app/tests/shared.test.$ext"
    rm "$app/src/shared.$ext"
  done
  rm -r "$app/src/old" "$app/src/alias.$ext" "$app/src/real.$ext" "$app/src/ignored.$ext" "$app/tests/real.test.$ext" \
    "$app/../outside.$ext" "$app/.gitignore"
}

section_setup_files() {
  local lang="$1" app
  committed_app
  setup_files "$app" "$lang"
}

section_playwright_setup() {
  local lang="$1" app
  committed_app
  playwright_setup "$app" "$lang"
  [ "$lang" != javascript ] || test_named_sources "$app"
  [ "$lang" != typescript ] || script_sources "$app" "$lang"
}

section_linked_sources() {
  local lang="$1" app
  committed_app
  linked_sources "$app" "$lang"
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
