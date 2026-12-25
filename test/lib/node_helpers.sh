#!/usr/bin/env bash

gated_kind() {
  bash -c 'UNGATED_NAMES=(.nvmrc); UNGATED_PATHS=(data/raw); . "$1"; cd "$2"; shift 2
    for path in "$@"; do
      if is_ungated "$path"; then echo "$path ungated"; elif is_bash_script "$path"; then echo "$path bash"; else echo "$path gated"; fi
    done' _ "$BIN_STUBS/bin/lib/gated.sh" "$@"
}

test_gated() {
  say "bin/lint holds every file to its linter but bash scripts and the files it names"
  local dir="$WORK/gated"
  mkdir -p "$dir/data" "$dir/app"
  : >"$dir/app/.nvmrc"
  : >"$dir/data/raw"
  : >"$dir/a.sh"
  printf '%s\n' '#!/usr/bin/env bash' >"$dir/deploy"
  printf 'plain text\n' >"$dir/notes.txt"
  assert_eq "$(gated_kind "$dir" app/.nvmrc data/raw a.sh deploy notes.txt | tr '\n' ' ')" \
    "app/.nvmrc ungated data/raw ungated a.sh bash deploy bash notes.txt gated " "what bin/lint does with each file"
}

eslint_probe() {
  PATH="$1:$PATH" bash -c '. "$1"; . "$2"; eslint_files a.ts 2>&1' _ "$BIN_STUBS/bin/lib/tmp.sh" "$BIN_STUBS/bin/lib/eslint.sh"
}

data_kind() {
  bash -c '. "$1"; cd "$2"; shift 2
    for path in "$@"; do if is_data "$path"; then echo "$path data"; else echo "$path code"; fi; done' \
    _ "$BIN_STUBS/bin/lib/gated.sh" "$@"
}

test_data_files() {
  say "bin/lint counts a binary file, a plain file no tool reads and what sits in public/ or e2e/fixtures/ as data, and no source as data"
  local dir="$WORK/data" name
  mkdir -p "$dir/public" "$dir/e2e/fixtures" "$dir/src" "$dir/tests"
  for name in public/robots.txt e2e/fixtures/a.csv public/app.js src/notes.txt tests/copy-list LICENSE .env.example src/a.svg \
    src/LICENSE.md .env.js Dockerfile.ts public/a.json e2e/fixtures/a.css e2e/fixtures.json src/a.json; do
    printf 'text\n' >"$dir/$name"
  done
  : >"$dir/src/empty"
  printf '\000\001' >"$dir/src/logo.png"
  printf '\000\001' >"$dir/src/odd.ts"
  assert_eq "$(data_kind "$dir" public/robots.txt e2e/fixtures/a.csv src/logo.png public/app.js src/notes.txt src/empty src/odd.ts \
    tests/copy-list LICENSE .env.example src/a.svg src/LICENSE.md .env.js Dockerfile.ts \
    public/a.json e2e/fixtures/a.css e2e/fixtures.json src/a.json |
    tr '\n' ' ')" "public/robots.txt data e2e/fixtures/a.csv data src/logo.png data public/app.js code src/notes.txt code \
src/empty code src/odd.ts code tests/copy-list data LICENSE data .env.example data src/a.svg data src/LICENSE.md code .env.js code \
Dockerfile.ts code public/a.json data e2e/fixtures/a.css data e2e/fixtures.json code src/a.json code " "which files are data"
}

test_eslint_files() {
  say "the shared ESLint run prints what no tool checks first and fails when ESLint does"
  local stubs="$WORK/node-stub"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'echo finding' 'echo crash >&2' 'echo unchecked >&3' "exit \"\$NODE_RC\"" >"$stubs/node"
  chmod +x "$stubs/node"
  NODE_RC=2 run_log eslint_probe "$stubs"
  assert_rc 1 "an ESLint run that fails"
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "unchecked finding crash " "the order the ESLint run printed in"
  NODE_RC=0 run_log eslint_probe "$stubs"
  assert_rc 0 "an ESLint run that passes"
}

vitest_probe() {
  (cd "$1" && bash -c 'set -euo pipefail; . "$1/tmp.sh"; . "$1/../_typescript/lib/sources.sh"
    . "$1/vitest.sh"; shift; vitest_files typescript "$@"' _ "$BIN_STUBS/bin/lib" "${@:2}")
}

test_vitest_files() {
  say "the shared Vitest run fails a source below 100% and one with no test"
  local app
  app="$(new_repo)"
  keep "$app"
  mkdir -p "$app/src" "$app/tests" "$app/node_modules/.bin"
  printf 'node_modules/\n' >"$app/.gitignore"
  : >"$app/src/a.ts"
  : >"$app/tests/a.test.ts"
  cat >"$app/node_modules/.bin/vitest" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
for arg in "$@"; do
  case "$arg" in
    --coverage.reportsDirectory=*) dir="${arg#*=}" ;;
  esac
done
jq -n --arg file "$PWD/src/a.ts" --argjson pct "$PCT" '{($file): ({pct: $pct} as $p | {functions: $p, lines: $p, branches: $p, statements: $p})}' \
  >"$dir/coverage-summary.json"
jq -n --arg file "$PWD/src/a.ts" '{($file): {s: ([range(12)] | map({key: "\(.)", value: (. % 12)}) | from_entries | .["1"] = 0),
  statementMap: ([range(12)] | map({key: "\(.)", value: {start: {line: (. + 1)}}}) | from_entries),
  f: {"0": 0}, fnMap: {"0": {loc: {start: {line: 40}}}}, b: {"0": [1, 0]},
  branchMap: {"0": {locations: [{start: {line: 50}}, {start: {line: 51}}]}}}}' >"$dir/coverage-final.json"
printf '%s\n' "${RESULTS:-{\}}" | jq --arg name "$PWD/tests/a.test.ts" \
  '{numPassedTests: 3, testResults: [{name: $name}]} + .' >"$dir/results.json"
EOF
  chmod +x "$app/node_modules/.bin/vitest"
  PCT=100 run_log vitest_probe "$app" --all
  assert_rc 0 "a Vitest run at 100%"
  grep -qx "bin/test: 3 passed" "${LAST_LOG}" || die "the Vitest run did not count its tests"
  PCT=99.5 run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run below 100%"
  grep -qxE "bin/test: src/a.ts at 99.50 functions, .* \(need 100% each\); not covered: line 1, 2, 40, 51" "${LAST_LOG}" ||
    die "the Vitest run did not name the source below the bar and its uncovered lines"
  PCT=100 RESULTS='{ "testResults": [] }' run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run that leaves a test file out"
  grep -qF "Vitest never ran tests/a.test.ts" "${LAST_LOG}" || die "the Vitest run did not name the test file left out"
  PCT=100 RESULTS='{ "testResults": [], "numPendingTests": 2 }' run_log vitest_probe "$app" --all -t one
  assert_rc 0 "a Vitest run told which tests to run"
  PCT=100 RESULTS='{ "numPendingTests": 2 }' run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run with a skipped test"
  grep -qF "bin/test: 2 test(s) skipped" "${LAST_LOG}" || die "the Vitest run did not count its skipped tests"
  PCT=100 RESULTS='{ "numTodoTests": 1 }' run_log vitest_probe "$app" tests/a.test.ts
  assert_rc 1 "a Vitest run with a todo"
  grep -qF "bin/test: 1 test(s) marked todo or given no body" "${LAST_LOG}" || die "the Vitest run did not count its todos"
  rm "$app/tests/a.test.ts"
  PCT=100 run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run with a source that has no test"
  grep -qF "no mirrored test for src/a.ts" "${LAST_LOG}" || die "the Vitest run did not name the source with no test"
}

playwright_lists() {
  local app="$1" name="$2" timeout="$3" total="$4" file line specs="[]"
  shift 4
  for file in "$@"; do
    line="${file#*:}"
    specs="$(jq --arg file "${file%:*}" --argjson line "$line" '. + [{file: $file, line: $line}]' <<<"$specs")"
  done
  jq -n --arg root "$app/e2e" --argjson timeout "$timeout" --argjson total "$total" --argjson specs "$specs" \
    '{config: {rootDir: $root, globalTimeout: $total, projects: [{testDir: $root, timeout: $timeout}]},
      suites: [{specs: $specs[:1], suites: [{specs: $specs[1:]}]}], errors: []}' >"$app/node_modules/pw-$name.json"
}

playwright_stub() {
  local app="$1"
  mkdir -p "$app/node_modules/.bin" "$app/e2e"
  cat >"$app/node_modules/.bin/playwright" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
while [ "$#" -gt 0 ]; do
  [ "$1" != --config ] || config="$2"
  shift
done
echo "a config's own output"
echo "${CI:-desk} $(basename "${PWTEST_CACHE_DIR:-shared}")" >>node_modules/pw-caches
case "$config" in
  /*)
    node --input-type=module -e 'const { default: whole } = await import(process.argv[1]);
      console.log(JSON.stringify({ ...whole, ready: process.env.E2E_READY }));' "$config" | tail -n 1 >node_modules/pw-whole.json
    cp node_modules/pw-all.json "$PLAYWRIGHT_JSON_OUTPUT_NAME"
    ;;
  *)
    own=node_modules/pw-own.json
    if [ -n "${CI:-}" ] && [ -f node_modules/pw-ci.json ]; then
      own=node_modules/pw-ci.json
    fi
    cp "$own" "$PLAYWRIGHT_JSON_OUTPUT_NAME" ;;
esac
EOF
  chmod +x "$app/node_modules/.bin/playwright"
}

playwright_elsewhere() {
  local app="$1" lang="$2"
  playwright_stub "$app"
  printf 'import "@playwright/test";\n' >"$app/e2e/home.spec.js"
  printf 'export default {};\n' >"$app/playwright.config.js"
  playwright_lists "$app" all 30000 0 home.spec.js:1
  playwright_lists "$app" own 600000 0 home.spec.js:1
  expect_fail leaf "$app" "$lang" test --all
  grep -qxF "bin/test: playwright.config.js: Playwright runs with timeout 600000, not its default 30000; delete the setting" \
    "${LAST_LOG}" || die "$lang bin/test passed a Playwright config that raises the time limit"
  rm -r "$app/node_modules" "$app/e2e" "$app/playwright.config.js"
}

playwright_plants() {
  local app="$1" lang="$2"
  playwright_stub "$app"
  printf 'export {};\n' | tee "$app/e2e/home.spec.js" "$app/e2e/old.spec.js" >/dev/null
  cat >"$app/playwright.config.js" <<'EOF'
process.env.E2E_READY = "yes";
console.log("a config's own output");
export default {
  testDir: "./e2e", tsconfig: "./tsconfig.e2e.json", grepInvert: /@slow/,
  reporter: [["list"], ["./e2e/reporter.js"]], globalSetup: "./e2e/setup.js", globalTeardown: "./e2e/teardown.js",
  webServer: { timeout: 120 * 1000 }, expect: { timeout: 10_000 }, use: { locale: "en" },
  projects: [{ name: "home", testDir: "e2e", testMatch: "*.e2e.js", grep: /home/, dependencies: ["old"] }, { name: "old" }],
};
EOF
  playwright_lists "$app" all 30000 0 home.spec.js:1 home.spec.js:2 old.spec.js:1
  playwright_lists "$app" own 30000 0 old.spec.js:1 home.spec.js:2 home.spec.js:1
  expect_ok leaf "$app" "$lang" test --all
  jq -e '.ready == "yes" and .use.locale == "en"
    and ([has("grepInvert", "webServer", "reporter", "globalSetup", "globalTeardown")] | any | not)
    and (.tsconfig | endswith("/tsconfig.e2e.json") and startswith("/")) and .projects[0].testMatch == "*.e2e.js"
    and (.projects[0] | has("grep") or has("dependencies") | not) and all(.projects[]; .testDir | startswith("/"))
    and .projects[-1].testIgnore == [] and .projects[0].respectGitIgnore == false' "$app/node_modules/pw-whole.json" >/dev/null ||
    die "$lang bin/test listed every test without the config the app loads: $(cat "$app/node_modules/pw-whole.json")"
  playwright_lists "$app" own 600000 900000 home.spec.js:1
  expect_fail leaf "$app" "$lang" test --all
  assert_eq "$(grep "^bin/test: .*Playwright" "${LAST_LOG}")" \
    "bin/test: playwright.config.js: Playwright runs with timeout 600000, not its default 30000; delete the setting
bin/test: playwright.config.js: Playwright runs with globalTimeout 900000; delete the setting
bin/test: Playwright never runs e2e/home.spec.js:2; remove the setting that leaves it out
bin/test: Playwright never runs e2e/old.spec.js:1; remove the setting that leaves it out" "what $lang bin/test says of a Playwright config"
  playwright_lists "$app" own 30000 0 home.spec.js:1 home.spec.js:2 old.spec.js:1
  playwright_lists "$app" ci 120000 3600000 home.spec.js:1 home.spec.js:2
  CI="" expect_fail leaf "$app" "$lang" test --all
  assert_eq "$(grep "^bin/test: .*Playwright" "${LAST_LOG}")" \
    "bin/test: playwright.config.js: Playwright runs with timeout 120000 when CI is set, not its default 30000; delete the setting
bin/test: playwright.config.js: Playwright runs with globalTimeout 3600000 when CI is set; delete the setting
bin/test: Playwright never runs e2e/old.spec.js:1; remove the setting that leaves it out" "what $lang bin/test says of a config that reads CI"
  playwright_lists "$app" own 30000 0 home.spec.js:1
  playwright_lists "$app" ci 30000 0 home.spec.js:1 home.spec.js:2 old.spec.js:1
  CI="" expect_ok leaf "$app" "$lang" test --all
  rm "$app/node_modules/pw-ci.json"
  jq '.errors = [{message: "Error: needs env"}] | .suites = []' "$app/node_modules/pw-all.json" >"$app/node_modules/pw-own.json"
  expect_fail leaf "$app" "$lang" test --all
  grep -qxF "bin/test: playwright.config.js: Playwright cannot list its tests: Error: needs env" "${LAST_LOG}" ||
    die "$lang bin/test hid why Playwright could not list its tests"
  jq '.errors = [{message: "Error: No tests found"}] | .suites = []' "$app/node_modules/pw-all.json" >"$app/node_modules/pw-own.json"
  rm -r "$app/e2e"
  expect_ok leaf "$app" "$lang" test --all
  rm "$app/node_modules/.bin/playwright" "$app/playwright.config.js" "$app"/node_modules/pw-*.json
}

test_playwright_held() {
  say "bin/test asks Playwright for its limits and its tests and names what a config changes"
  local app
  app="$(new_repo)"
  keep "$app"
  mkdir -p "$app/node_modules/.bin" "$app/e2e"
  printf 'node_modules/\n' >"$app/.gitignore"
  run_log held_probe "$app"
  assert_rc 0 "an app with no Playwright config"
  printf 'export default {};\n' >"$app/playwright.config.ts"
  run_log held_probe "$app"
  assert_rc 0 "an app with a config and no Playwright"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "loading" >&2' 'printf "\\033[31mError: BASE_URL is required\\033[39m\\n    at config.ts:4:9\\n" >&2' 'exit 1' \
    >"$app/node_modules/.bin/playwright"
  chmod +x "$app/node_modules/.bin/playwright"
  run_log held_probe "$app"
  assert_rc 1 "a Playwright that cannot start"
  assert_eq "$(cat "${LAST_LOG}")" "bin/test: playwright.config.ts: Playwright cannot list its tests: Error: BASE_URL is required" \
    "what a Playwright that cannot start says"
  mkdir "$app/client"
  mv "$app/node_modules" "$app/e2e" "$app/playwright.config.ts" "$app/client/"
  playwright_stub "$app/client"
  printf 'import "@playwright/test";\n' >"$app/client/e2e/home.spec.js"
  printf 'test("a unit test Playwright does not run");\n' >"$app/client/e2e/unit.test.js"
  playwright_lists "$app/client" all 30000 0 home.spec.js:1
  playwright_lists "$app/client" own 30000 0 home.spec.js:1
  CI="" run_log held_probe "$app"
  assert_rc 0 "a Playwright installed in the config's own folder"
  assert_eq "$(sort -u "$app/client/node_modules/pw-caches")" "desk cache
true cache-ci" "the compile caches of two listings that run at once"
  assert_eq "$(jq .projects[0].respectGitIgnore "$app/client/node_modules/pw-whole.json")" true \
    "whether git-ignored copies stay out where the config names no test folder"
  jq '.errors = [{message: "Error: BASE_URL is required"}] | .suites = [] | del(.config)' "$app/client/node_modules/pw-own.json" \
    >"$app/client/node_modules/pw-ci.json"
  CI="" run_log held_probe "$app"
  assert_rc 0 "a Playwright config that fails only when CI is set"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/test: client/playwright.config.ts: Playwright cannot list its tests when CI is set: Error: BASE_URL is required; its limits there are not checked" \
    "what a Playwright config that fails only when CI is set says"
  rm "$app/client/node_modules/pw-ci.json"
  CI=true run_log held_probe "$app"
  assert_rc 0 "a Playwright config read where CI is set"
  mkdir "$app/client/e2e/support"
  printf 'import { test } from "./support/index.js";\n' >"$app/client/e2e/cart.spec.js"
  printf 'export * from "./base";\n' >"$app/client/e2e/support/index.ts"
  printf 'import "./index";\nexport { test } from "@playwright/test";\n' >"$app/client/e2e/support/base.ts"
  printf 'import "./unit.test.js";\nimport "./gone";\n' >"$app/client/e2e/other.test.js"
  run_log held_probe "$app"
  assert_eq "$(jq '.projects[-1].testMatch | length' "$app/client/node_modules/pw-whole.json")" 2 \
    "how many specs lead to Playwright, by name or through the app's own files"
  rm -r "$app/client/e2e/support" "$app/client/e2e/cart.spec.js" "$app/client/e2e/other.test.js"
  playwright_lists "$app/client" own 10000 600000 home.spec.js:1
  run_log held_probe "$app"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/test: client/playwright.config.ts: Playwright runs with timeout 10000, not its default 30000; delete the setting
bin/test: client/playwright.config.ts: Playwright runs with globalTimeout 600000; delete the setting" "what a limit below the default says"
  playwright_lists "$app/client" own 0 0 home.spec.js:1
  run_log held_probe "$app"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/test: client/playwright.config.ts: Playwright runs with timeout 0, not its default 30000; delete the setting" "what no limit says"
  playwright_lists "$app/client" own 90000 0
  run_log held_probe "$app"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/test: client/playwright.config.ts: Playwright runs with timeout 90000, not its default 30000; delete the setting
bin/test: Playwright never runs client/e2e/home.spec.js:1; remove the setting that leaves it out" "what a config in a folder is told"
  mv "$app/client/playwright.config.ts" "$app/client/playwright.visual.config.ts"
  printf 'export default { timeout: 1 };\n' >"$app/client/playwright.base.config.ts"
  printf 'import base from "./playwright.base.config";\nexport default base;\n' >"$app/client/slow.playwright.config.ts"
  run_log held_probe "$app"
  assert_eq "$(grep -o "client/.*timeout 90000" "${LAST_LOG}")" "client/playwright.visual.config.ts: Playwright runs with timeout 90000
client/slow.playwright.config.ts: Playwright runs with timeout 90000" "the configs whose time limit was read"
  rm "$app/client/playwright.base.config.ts" "$app/client/slow.playwright.config.ts"
  mv "$app/client/playwright.visual.config.ts" "$app/client/playwright.config.ts"
  printf '{ "devDependencies": { "@playwright/test": "1.0.0" } }\n' >"$app/package.json"
  rm -r "$app/client/node_modules"
  run_log held_probe "$app"
  assert_rc 1 "a listed Playwright that is not installed"
  grep -q "^bin/test: client/playwright.config.ts: Playwright is not installed; install the packages of .*/package.json$" "${LAST_LOG}" ||
    die "a listed Playwright that is not installed was not named"
}

held_probe() {
  (cd "$1" && bash -c 'set -euo pipefail; . "$1/tmp.sh"; . "$1/../_typescript/lib/sources.sh"
    . "$1/vitest.sh"; playwright_held' _ "$BIN_STUBS/bin/lib")
}

mocha_stub() {
  mkdir -p "$1/node_modules/mocha/lib/cli" "$1/node_modules/.bin"
  printf '{ "name": "mocha", "version": "12.0.3" }\n' >"$1/node_modules/mocha/package.json"
  printf '%s\n' 'const { readFileSync } = require("node:fs");' \
    'const config = JSON.parse(readFileSync("mocha.settings", "utf8"));' \
    'console.log("[dotenv] injecting env (2) from .env");' \
    'if (process.env.CI && config.quits) { console.error("DATABASE_URL is required"); process.exit(1); }' \
    'if (config.module) Object.assign(config, require(process.cwd() + "/" + config.module).default);' \
    'exports.loadOptions = (argv) => { if (config.broken) throw new Error("bad YAML\nat line 1"); return { timeout: 2000, ...config, ...(process.env.CI ? config.ci : {}), ...(argv.includes("-t") ? { timeout: argv[argv.indexOf("-t") + 1] } : {}) }; };' \
    >"$1/node_modules/mocha/lib/cli/options.cjs"
  printf '%s\n' '#!/usr/bin/env bash' 'exec node --test "$@"' >"$1/node_modules/.bin/mocha"
  chmod +x "$1/node_modules/.bin/mocha"
  printf '{}\n' >"$1/mocha.settings"
}

mocha_says() {
  printf '%s\n' "$2" >"$1/mocha.settings"
  jq -n --arg test "$3" --arg unit "${4:-}" '{scripts: {test: $test, "test:unit": $unit}}' >"$1/package.json"
  (cd "$1" && bash -c '. "$1"; mocha_settings' _ "$BIN_STUBS/bin/_javascript/lib/mocha.sh")
}

test_mocha_settings() {
  say "bin/test asks Mocha for its settings and names a raised limit or a filter"
  local app="$WORK/mocha"
  mkdir "$app"
  mocha_stub "$app"
  assert_eq "$(mocha_says "$app" '{}' 'mocha --exit')" "" "what Mocha's defaults say"
  assert_eq "$(mocha_says "$app" '{ "broken": true }' 'mocha')" "Mocha cannot read its settings: bad YAML" "what a broken config says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 9000, "grep": "x" }' 'node --test')" "" "what another runner says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 500 }' 'mocha')" \
    "Mocha runs with timeout 500, not its default 2000; delete the setting" "what a limit below the default says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 0 }' 'mocha')" \
    "Mocha runs with timeout 0, not its default 2000; delete the setting" "what no limit says"
  assert_eq "$(mocha_says "$app" '{ "timeout": 0 }' 'ts-mocha' && mocha_says "$app" '{ "timeout": 0 }' 'node node_modules/mocha/bin/mocha.js')" \
    "Mocha runs with timeout 0, not its default 2000; delete the setting
Mocha runs with timeout 0, not its default 2000; delete the setting" "what Mocha says under its other names"
  assert_eq "$(mocha_says "$app" '{ "fgrep": "x" }' 'NODE_ENV=test node_modules/.bin/mocha -t "9000" tests')" \
    "Mocha runs with timeout 9000, not its default 2000; delete the setting
Mocha runs with fgrep, which leaves tests out of the run; remove the setting" "what a script's options say"
  assert_eq "$(mocha_says "$app" '{ "grep": "x" }' 'npm run lint && npm run --silent test:unit -- -t 9000' 'c8 mocha')" \
    "Mocha runs with timeout 9000, not its default 2000; delete the setting
Mocha runs with grep, which leaves tests out of the run; remove the setting" "what a script that calls another says"
  assert_eq "$(mocha_says "$app" '{ "grep": "x" }' 'npm run test:unit' 'npm test')" "" "what scripts that call each other say"
  assert_eq "$(CI="" mocha_says "$app" '{ "ci": { "timeout": 10000 } }' 'mocha')" \
    "Mocha runs with timeout 10000 when CI is set, not its default 2000; delete the setting" "what a config that reads CI says"
  printf 'export default { timeout: process.env.CI ? 20000 : 2000 };\n' >"$app/settings.mjs"
  assert_eq "$(CI="" mocha_says "$app" '{ "module": "settings.mjs" }' 'mocha')" \
    "Mocha runs with timeout 20000 when CI is set, not its default 2000; delete the setting" "what an ES module that reads CI says"
  CI="" run_log mocha_says "$app" '{ "quits": true }' 'mocha'
  assert_rc 0 "a config that quits when CI is set"
  assert_eq "$(grep "^bin/test\|^Mocha\|^DATABASE" "${LAST_LOG}")" \
    "bin/test: Mocha cannot read its settings when CI is set: DATABASE_URL is required; its limits there are not checked" \
    "what a config that quits when CI is set says"
  mkdir "$app/api"
  assert_eq "$(mocha_says "$app/api" '{ "timeout": 60000 }' 'mocha')" \
    "Mocha runs with timeout 60000, not its default 2000; delete the setting" "what a Mocha installed above the app says"
}

data_plants() {
  mkdir -p "$1/public" "$1/e2e/fixtures" "$1/src/pages"
  printf '\000\001' >"$1/public/favicon.ico"
  printf '\000\001' >"$1/src/logo.png"
  printf 'User-agent: *\n' >"$1/public/robots.txt"
  printf 'name,rate\n' >"$1/e2e/fixtures/roster.csv"
  printf 'plain text\n' >"$1/src/pages/notes.txt"
}

data_checked() {
  ! grep -qE "favicon\.ico|logo\.png|robots\.txt|roster\.csv" "${LAST_LOG}" || die "$2 lint failed a file that is not code"
  grep -q "src/pages/notes.txt: no formatter" "${LAST_LOG}" || die "$2 lint let a text file among the sources through"
  rm -r "$1/public" "$1/e2e" "$1/src/pages" "$1/src/logo.png"
}

script_comments() {
  local app="$1" lang="$2" ext=js plants=()
  mkdir "$app/src/forms"
  if [ "$lang" = typescript ]; then
    ext=ts
    jsx_forms "$app/src/forms"
    rm "$app/src/forms/"Page.*js*
    plants=(Page.tsx Pick.tsx)
  fi
  plants+=("tool.$ext" "made.$ext")
  printf '%s\n' '#!/usr/bin/env node' 'export const link = "https://example.com";' "@@ flagged" | sed -e "s,@,/,g" >"$app/src/forms/tool.$ext"
  cp "$app/src/forms/tool.$ext" "$app/src/forms/made.$ext"
  printf 'made.* linguist-generated\n' >"$app/../.gitattributes"
  expect_fail leaf "$app" "$lang" lint "${plants[@]/#/src/forms/}"
  sed -nE 's|^src/forms/(.*): a comment.*|\1|p' "${LAST_LOG}" | sort >"$WORK/comments.found"
  grep -Hn flagged "$app"/src/forms/[Pt]* | sed -E 's|^.*/([^/:]+:[0-9]+):.*|\1|' | sort >"$WORK/comments.planted"
  assert_eq "$(cat "$WORK/comments.found")" "$(cat "$WORK/comments.planted")" "the comments $lang lint found"
  rm -r "$app/src/forms" "$app/../.gitattributes"
}

html_page() {
  local app="$1" lang="$2"
  printf '%s\n' '<!doctype html>' '<html lang="en">' '  <head>' '    <title>App</title>' '  </head>' '  <body></body>' '</html>' \
    >"$app/index.html"
  expect_ok leaf "$app" "$lang" lint index.html
  expect_ok leaf "$app" "$lang" format --check index.html
  expect_ok leaf "$app" "$lang" lint --all
  rm "$app/index.html"
}
