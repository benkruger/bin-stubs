#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

runs_playwright() {
  bash -c 'set -euo pipefail; cd "$1"; . "$2/workspace.sh"; . "$2/qa.sh"; shift 2; run_playwright "$PWD" "$@"' qa \
    "$1" "$BIN_STUBS/bin/lib" "${@:2}"
}

test_run_playwright() {
  say "Playwright runs the specs it is given, and a failing one fails the run"
  local app="$WORK/app"
  mkdir -p "$app/node_modules/.bin"
  cat >"$app/node_modules/.bin/playwright" <<'EOF'
#!/usr/bin/env bash
[ "$1" = test ] || exit 0
echo "ran ${*: -1}"
[ "${*: -1}" != e2e/broken.spec.ts ]
EOF
  chmod +x "$app/node_modules/.bin/playwright"
  expect_ok runs_playwright "$app" e2e/home.spec.ts
  assert_eq "$(cat "${LAST_LOG}")" "ran e2e/home.spec.ts" "the spec Playwright ran"
  expect_fail runs_playwright "$app" e2e/broken.spec.ts
  grep -q "^bin/qa: an end-to-end test failed; " "${LAST_LOG}" || die "bin/qa did not say an end-to-end test failed"
}

run_tests test_run_playwright
