#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load node_helpers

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
  cp "$app/client/node_modules/pw-all.json" "$WORK/pw-all.keep"
  jq '.errors = [{message: "SyntaxError: Unexpected token"}]' "$WORK/pw-all.keep" >"$app/client/node_modules/pw-all.json"
  run_log held_probe "$app"
  assert_rc 1 "a spec the config leaves out and Playwright cannot load"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/test: client/playwright.config.ts: Playwright cannot list the tests it leaves out: SyntaxError: Unexpected token" \
    "what a spec Playwright cannot load says"
  mv "$WORK/pw-all.keep" "$app/client/node_modules/pw-all.json"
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

test_playwright_setup_files() {
  say "Playwright names the files that start and end its run"
  local app
  app="$(new_repo)"
  keep "$app"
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

playwright_names() {
  (cd "$1" && bash -c 'set -euo pipefail; . "$1/tmp.sh"; . "$1/playwright.sh"; playwright_setup_files' _ "$BIN_STUBS/bin/lib")
}

run_tests test_playwright_held test_playwright_setup_files
