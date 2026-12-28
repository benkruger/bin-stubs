#!/usr/bin/env bash

load guards language_cases seeds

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

mocha_stub() {
  mkdir -p "$1/node_modules/mocha/lib/cli"
  printf '{ "name": "mocha", "version": "12.0.3" }\n' >"$1/node_modules/mocha/package.json"
  printf '%s\n' 'const { readFileSync } = require("node:fs");' \
    'const config = JSON.parse(readFileSync("mocha.settings", "utf8"));' \
    'console.log("[dotenv] injecting env (2) from .env");' \
    'if (process.env.CI && config.needs) throw new Error("DATABASE_URL is required");' \
    'if (config.module) Object.assign(config, require(process.cwd() + "/" + config.module).default);' \
    'exports.loadOptions = (argv) => { if (config.broken) throw new Error("bad YAML\nat line 1"); return { timeout: 2000, ...config, ...(process.env.CI ? config.ci : {}), ...(argv.includes("-t") ? { timeout: argv[argv.indexOf("-t") + 1] } : {}) }; };' \
    >"$1/node_modules/mocha/lib/cli/options.cjs"
  saying "$1/node_modules/.bin/mocha" 'exec node --test "$@"'
  printf '{}\n' >"$1/mocha.settings"
}

data_plants() {
  mkdir -p "$1/public" "$1/e2e/fixtures" "$1/src/pages"
  printf '\000\001' >"$1/public/favicon.ico"
  printf '\000\001' >"$1/src/logo.png"
  printf 'User-agent: *\n' >"$1/public/robots.txt"
  printf 'name,rate\n' >"$1/e2e/fixtures/roster.csv"
  printf 'plain text\n' | tee "$1/notes.txt" >"$1/src/pages/notes.txt"
  printf '# Notes\n\n#Heading\n' >"$1/NOTES.md"
  printf '%s\n' '#!/usr/bin/env bash' 'echo deployed' >"$1/deploy"
  printf '%s\n' 'helper() {' '  echo hi' '}' >"$1/helpers.sh"
}

data_checked() {
  ! grep -qE "favicon\.ico|logo\.png|robots\.txt|roster\.csv" "${LAST_LOG}" || die "$2 lint failed a file that is not code"
  grep -q "src/pages/notes.txt: no formatter" "${LAST_LOG}" || die "$2 lint let a text file among the sources through"
  grep -q "^notes.txt: no formatter" "${LAST_LOG}" || die "$2 lint let a file with no formatter through"
  ! grep -q "NOTES.md" "${LAST_LOG}" || die "$2 lint linted Markdown the guards lint"
  ! grep -qE "(deploy|helpers\.sh): no" "${LAST_LOG}" || die "$2 lint held a bash script to its own tools"
  rm -r "$1/public" "$1/e2e" "$1/src/pages" "$1/src/logo.png" "$1/notes.txt" "$1/NOTES.md" "$1/deploy" "$1/helpers.sh"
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
