#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

qa_app() {
  stub_app
  playwright="$app/node_modules/.bin/playwright"
  saying "$playwright"
  cat >>"$playwright" <<'EOF'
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
}

app_clean() {
  [ ! -e "$app/test-results" ] && [ ! -e "$app/playwright-report" ] || die "$lang bin/qa left Playwright's output in the app"
}

test_qa() {
  say "$lang bin/qa"
  local app log playwright out
  qa_app
  stubbed CI=1 "$app/bin/qa" e2e/home.spec.ts
  assert_rc 0 "$lang bin/qa"
  grep -qx "playwright install chromium" "$log" || die "$lang bin/qa did not install Chromium"
  grep -qE "^playwright test --output .+/test-results --config .+/playwright.config.mjs e2e/home.spec.ts$" "$log" ||
    die "$lang bin/qa did not run Playwright on the spec"
  grep -qE "^export default \{ testDir: \".+/$lang/e2e\" \};$" "$log" ||
    die "$lang bin/qa with no Playwright config did not keep Playwright to e2e/"
  out="$(sed -n 's|^playwright test --output \(.*\)/test-results .*|\1|p' "$log")"
  [ ! -e "$out" ] || die "$lang bin/qa left its Playwright output in $out after a passing run"
  app_clean
  plant playwright.config.ts 'export default {};'
  stubbed CI=1 "$app/bin/qa"
  assert_rc 0 "$lang bin/qa with a Playwright config"
  grep -qE "^playwright test --output .+/test-results$" "$log" ||
    die "$lang bin/qa with a Playwright config did not leave Playwright to it"
  stubbed CI=1 QA_WARN=1 "$app/bin/qa"
  assert_rc 1 "$lang bin/qa on a run that printed a warning"
  said "bin/qa: the run printed a warning" "bin/qa passed a warning"
  stubbed CI=1 QA_NODE_WARN='"the page is slow"' "$app/bin/qa"
  assert_rc 1 "$lang bin/qa on a run Node warned in"
  grep -qE "^\(node:[0-9]+\) Warning: the page is slow$" "${LAST_LOG}" || die "$lang bin/qa did not show Node's warning"
  stubbed CI=1 QA_NODE_WARN='"new", "ExperimentalWarning"' "$app/bin/qa"
  assert_rc 0 "$lang bin/qa on a run that used an experimental part of Node"
}

test_qa_fails() {
  say "$lang bin/qa keeps the report of a failing run, and names what it lacks"
  local app playwright out
  qa_app
  stubbed CI=1 QA_FAIL=1 "$app/bin/qa"
  assert_rc 1 "$lang bin/qa on a failing end-to-end test"
  out="$(sed -n "s|^bin/qa: an end-to-end test failed; Playwright's results and report are in ||p" "${LAST_LOG}")"
  [ -n "$out" ] && [ -f "$out/playwright-report/index.html" ] && [ -f "$out/test-results/.last-run.json" ] ||
    die "$lang bin/qa on a failing end-to-end test did not keep Playwright's report and name its folder"
  [[ "$out" == */kept.?????? ]] || die "$lang bin/qa did not keep Playwright's report in a folder of its own: $out"
  rm -r "$out"
  app_clean
  stubbed CI="" NVM_DIR="$WORK/no-nvm" "$app/bin/qa"
  assert_rc 1 "$lang bin/qa on an app that pins no Node"
  said "toolchain: .nvmrc is missing" "bin/qa did not check the toolchain"
  rm "$playwright"
  stubbed CI=1 "$app/bin/qa"
  assert_rc 1 "$lang bin/qa on an app with no Playwright"
  said "bin/qa: this app has no Playwright; add @playwright/test as a dev dependency"
}

run_tests test_qa test_qa_fails
