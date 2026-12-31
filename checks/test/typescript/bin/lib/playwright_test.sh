#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate node_helpers

holding() {
  # shellcheck source=typescript/bin/lib/twins.sh
  . "$LIB/twins.sh"
  # shellcheck source=typescript/bin/lib/sources.sh
  . "$LIB/sources.sh"
  playwright_held
  return "$SHORT"
}

held_probe() {
  export -f holding
  LIB="$BIN_STUBS/typescript/bin/lib" helper_probe "$app" typescript/bin/lib/playwright.sh holding
}

held_says() {
  run_log held_probe
  assert_eq "$(cat "${LAST_LOG}")" "$1" "$2"
}

test_playwright_held() {
  say "bin/test asks Playwright for its limits and its tests and names what a config changes"
  local app
  app="$(new_repo)"
  keep "$app"
  mkdir -p "$app/node_modules/.bin" "$app/e2e"
  printf 'node_modules/\n' >"$app/.gitignore"
  held_says "" "an app with no Playwright config"
  printf 'export default {};\n' >"$app/playwright.config.ts"
  held_says "bin/test: playwright.config.ts: this app has no Playwright; add @playwright/test as a dev dependency" \
    "a config with no Playwright installed"
  saying "$app/node_modules/.bin/playwright" 'echo "loading" >&2' \
    'printf "\\033[31mError: BASE_URL is required\\033[39m\\n    at config.ts:4:9\\n" >&2' 'exit 1'
  held_says "bin/test: playwright.config.ts: Playwright cannot list its tests: Error: BASE_URL is required" \
    "what a Playwright that cannot start says"
  assert_rc 1 "a Playwright that cannot start"
  playwright_stub "$app"
  printf 'import "@playwright/test";\n' >"$app/e2e/home.spec.js"
  playwright_lists "$app" all 30000 0 home.spec.js:1
  playwright_lists "$app" own 30000 0 home.spec.js:1
  CI="" held_says "" "a Playwright that runs every test"
  assert_eq "$(sort -u "$app/node_modules/pw-caches")" "desk cache
true cache-ci" "the compile caches of two listings that run at once"
  assert_eq "$(jq .projects[0].respectGitIgnore "$app/node_modules/pw-whole.json")" true \
    "whether git-ignored copies stay out where the config names no test folder"
  jq '.errors = [{message: "Error: BASE_URL is required"}] | .suites = [] | del(.config)' "$app/node_modules/pw-own.json" \
    >"$app/node_modules/pw-ci.json"
  CI="" held_says \
    "bin/test: playwright.config.ts: Playwright cannot list its tests when CI is set: Error: BASE_URL is required; its limits there are not checked" \
    "what a Playwright config that fails only when CI is set says"
  assert_rc 0 "a Playwright config that fails only when CI is set"
  rm "$app/node_modules/pw-ci.json"
  CI=true held_says "" "a Playwright config read where CI is set"
  cp "$app/node_modules/pw-all.json" "$WORK/pw-all.keep"
  jq '.errors = [{message: "SyntaxError: Unexpected token"}]' "$WORK/pw-all.keep" >"$app/node_modules/pw-all.json"
  held_says "bin/test: playwright.config.ts: Playwright cannot list the tests it leaves out: SyntaxError: Unexpected token" \
    "what a spec Playwright cannot load says"
  mv "$WORK/pw-all.keep" "$app/node_modules/pw-all.json"
  playwright_lists "$app" own 10000 600000 home.spec.js:1
  held_says "bin/test: playwright.config.ts: Playwright runs with timeout 10000, not its default 30000; delete the setting
bin/test: playwright.config.ts: Playwright runs with globalTimeout 600000; delete the setting" "what a limit below the default says"
  playwright_lists "$app" own 0 0 home.spec.js:1
  held_says "bin/test: playwright.config.ts: Playwright runs with timeout 0, not its default 30000; delete the setting" "what no limit says"
  playwright_lists "$app" own 90000 0
  held_says "bin/test: playwright.config.ts: Playwright runs with timeout 90000, not its default 30000; delete the setting
bin/test: Playwright never runs e2e/home.spec.js:1; remove the setting that leaves it out" "what a raised limit says"
}

playwright_names() { helper_probe "$1" typescript/bin/lib/playwright.sh playwright_setup_files; }

test_playwright_setup_files() {
  say "Playwright names the files that start and end its run"
  local app
  app="$(new_repo)"
  keep "$app"
  assert_eq "$(playwright_names "$app")" "" "the setup files of an app with no Playwright"
  playwright_stub "$app"
  touch "$app/e2e/start.js" "$app/end.js" "$app/both.js"
  assert_eq "$(playwright_names "$app")" "" "the setup files of an app with no Playwright config"
  printf '%s\n' 'export default { globalSetup: ["./start", "../both.js"], globalTeardown: "../end.js" };' >"$app/e2e/playwright.config.js"
  assert_eq "$(playwright_names "$app")" "e2e/start.js
both.js
end.js" "the setup files Playwright names"
  printf 'throw new Error("no config");\n' >"$app/e2e/playwright.config.js"
  assert_eq "$(playwright_names "$app")" "" "the setup files of a config that fails"
}

run_tests test_playwright_held test_playwright_setup_files
