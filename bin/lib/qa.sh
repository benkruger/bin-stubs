#!/usr/bin/env bash

# shellcheck source=tmp.sh
. "${BASH_SOURCE[0]%/*}/tmp.sh"
# shellcheck source=warnings.sh
. "${BASH_SOURCE[0]%/*}/warnings.sh"

run_playwright() {
  local root="$1" playwright out config=() rc=0 saved
  shift
  unset NO_COLOR NODE_DISABLE_COLORS
  playwright="$(node_bin playwright)"
  if [ ! -x "$playwright" ]; then
    echo "bin/qa: this app has no Playwright; add @playwright/test as a dev dependency" >&2
    exit 1
  fi
  "$playwright" install chromium

  out="$(tmp_dir bin-qa)"
  if ! compgen -G "$root/playwright.config.*" >/dev/null; then
    jq -n -r --arg dir "$root/e2e" '"export default { testDir: \($dir | tojson) };"' >"$out/playwright.config.mjs"
    config=(--config "$out/playwright.config.mjs")
  fi
  PLAYWRIGHT_HTML_OUTPUT_DIR="$out/playwright-report" PLAYWRIGHT_BLOB_OUTPUT_DIR="$out/blob-report" \
    "$playwright" test --output "$out/test-results" ${config[@]+"${config[@]}"} "$@" 2>&1 | tee "$out/qa.log" || rc=$?
  if [ "$rc" -ne 0 ]; then
    saved="$(tmp_keep qa)"
    cp -R "$out/." "$saved/"
    echo "bin/qa: an end-to-end test failed; Playwright's results and report are in $saved" >&2
    exit "$rc"
  fi
  if printed_warning "$NODE_WARNINGS" "$out/qa.log"; then
    echo "bin/qa: the run printed a warning (above)" >&2
    exit 1
  fi
}
