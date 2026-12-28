#!/usr/bin/env bash

load seeds_svelte

qa_repo() {
  local lang playwright
  repo="$(new_repo)"
  keep "$repo"
  stubs="$repo/.stubs"
  home="$repo/.home"
  log="$repo/stub.log"
  mkdir -p "$stubs" "$home"
  cat >"$stubs/bundle" <<'EOF'
#!/usr/bin/env bash
printf 'bundle %s\n' "$*" >>"$STUB_LOG"
[ "$1" = exec ] || exit 0
printf 'coverage %s %s\n' "${BIN_COVERAGE_PATH:-}" "${RUBYOPT:-}" >>"$STUB_LOG"
[ -z "${QA_WARN:-}" ] || echo "DEPRECATION WARNING: an old call"
[ -z "${QA_FAIL:-}" ] || exit 1
[ -z "${QA_COVERAGE:-}" ] || echo "${QA_SUMMARY:-1 runs, 1 assertions, 0 failures, 0 errors, 0 skips}"
[ -z "${QA_COVERAGE:-}" ] || exit 2
EOF
  chmod +x "$stubs/bundle"
  copy_bin "$repo"
  for lang in typescript svelte javascript; do
    stub_npm_install "$repo/$lang"
    mkdir -p "$repo/$lang/node_modules/.bin"
    playwright="$repo/$lang/node_modules/.bin/playwright"
    cat >"$playwright" <<'EOF'
#!/usr/bin/env bash
printf 'playwright %s\n' "$*" >>"$STUB_LOG"
[ "$1" = test ] || exit 0
results=test-results
while [ "$#" -gt 0 ]; do
  [ "$1" != --output ] || results="$2"
  [ "$1" != --config ] || cat "$2" >>"$STUB_LOG"
  shift
done
mkdir -p "$results" "${PLAYWRIGHT_HTML_OUTPUT_DIR:-playwright-report}"
printf '{}\n' >"$results/.last-run.json"
printf '<html>\n' >"${PLAYWRIGHT_HTML_OUTPUT_DIR:-playwright-report}/index.html"
[ -z "${QA_WARN:-}" ] || echo "Warning: a slow page"
[ -z "${QA_NODE_WARN:-}" ] || node -e "process.emitWarning($QA_NODE_WARN)"
echo "  ok 1 loads without a DeprecationWarning"
[ -z "${QA_FAIL:-}" ] || exit 1
EOF
    chmod +x "$playwright"
  done
  printf '{}\n' >"$repo/typescript/package.json"
  stub_svelte "$repo/svelte"
  printf '{}\n' >"$repo/typescript/tsconfig.json"
  printf '{}\n' >"$repo/javascript/package.json"
  mkdir -p "$repo/rails"
  printf "source 'https://rubygems.org'\n" >"$repo/rails/Gemfile"
}

qa_playwright() {
  local lang="$1" out
  : >"$log"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang" e2e/home.spec.ts
  assert_rc 0 "$lang bin/qa"
  grep -qx "playwright install chromium" "$log" || die "$lang bin/qa did not install Chromium"
  grep -qE "^playwright test --output .+/test-results --config .+/playwright.config.mjs e2e/home.spec.ts$" "$log" ||
    die "$lang bin/qa did not run Playwright on the spec"
  grep -qE "^export default \{ testDir: \".+/$lang/e2e\" \};$" "$log" ||
    die "$lang bin/qa with no Playwright config did not keep Playwright to e2e/"
  out="$(sed -n 's|^playwright test --output \(.*\)/test-results .*|\1|p' "$log")"
  [ ! -e "$out" ] || die "$lang bin/qa left its Playwright output in $out after a passing run"
  [ ! -e "$repo/$lang/test-results" ] && [ ! -e "$repo/$lang/playwright-report" ] ||
    die "$lang bin/qa left Playwright's output in the app"
  printf 'export default {};\n' >"$repo/$lang/playwright.config.ts"
  : >"$log"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 0 "$lang bin/qa with a Playwright config"
  grep -qE "^playwright test --output .+/test-results$" "$log" ||
    die "$lang bin/qa with a Playwright config did not leave Playwright to it"
  rm "$repo/$lang/playwright.config.ts"
  run_log env CI=1 QA_WARN=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 1 "$lang bin/qa on a run that printed a warning"
  grep -q "bin/qa: the run printed a warning" "${LAST_LOG}" || die "$lang bin/qa passed a warning"
  run_log env CI=1 QA_NODE_WARN='"the page is slow"' PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 1 "$lang bin/qa on a run Node warned in"
  grep -qE "^\(node:[0-9]+\) Warning: the page is slow$" "${LAST_LOG}" || die "$lang bin/qa did not show Node's warning"
  run_log env CI=1 QA_NODE_WARN='"new", "ExperimentalWarning"' PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 0 "$lang bin/qa on a run that used an experimental part of Node"
  run_log env CI=1 QA_FAIL=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 1 "$lang bin/qa on a failing end-to-end test"
  out="$(sed -n "s|^bin/qa: an end-to-end test failed; Playwright's results and report are in ||p" "${LAST_LOG}")"
  [ -n "$out" ] && [ -f "$out/playwright-report/index.html" ] && [ -f "$out/test-results/.last-run.json" ] ||
    die "$lang bin/qa on a failing end-to-end test did not keep Playwright's report and name its folder"
  [[ "$out" == "$BIN_TMP_HOME"/kept/qa.?????? ]] || die "$lang bin/qa kept Playwright's report outside $BIN_TMP_HOME/kept: $out"
  rm -r "$out"
  [ ! -e "$repo/$lang/test-results" ] && [ ! -e "$repo/$lang/playwright-report" ] ||
    die "$lang bin/qa left Playwright's output in the app"
  run_log env CI="" NVM_DIR="$WORK/no-nvm" PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 1 "$lang bin/qa on an app that pins no Node"
  grep -q "toolchain: .nvmrc is missing" "${LAST_LOG}" || die "$lang bin/qa did not check the toolchain"
  rm "$repo/$lang/node_modules/.bin/playwright"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/qa" "$lang"
  assert_rc 1 "$lang bin/qa on an app with no Playwright"
  grep -qxF "bin/qa: this app has no Playwright; add @playwright/test as a dev dependency" "${LAST_LOG}" ||
    die "$lang bin/qa did not say the app has no Playwright"
}
