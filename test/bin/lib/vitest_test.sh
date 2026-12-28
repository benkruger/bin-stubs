#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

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
    --json=*)
      jq -n --arg file "$PWD/${LISTED:-tests/a.test.ts}" '[{file: $file}]' >"${arg#*=}"
      exit 0
      ;;
  esac
done
jq -n --arg file "$PWD/src/a.ts" --argjson pct "$PCT" '{($file): ({pct: $pct} as $p | {functions: $p, lines: $p, branches: $p, statements: $p})}' \
  >"$dir/coverage-summary.json"
jq -n --arg file "$PWD/src/a.ts" '{($file): {s: ([range(12)] | map({key: "\(.)", value: (. % 12)}) | from_entries | .["1"] = 0),
  statementMap: ([range(12)] | map({key: "\(.)", value: {start: {line: (. + 1)}}}) | from_entries),
  f: {"0": 0}, fnMap: {"0": {loc: {start: {line: 40}}}}, b: {"0": [1, 0]},
  branchMap: {"0": {locations: [{start: {line: 50}}, {start: {line: 51}}]}}}}' >"$dir/coverage-final.json"
printf '{ "numPassedTests": 3 }\n' >"$dir/results.json"
EOF
  chmod +x "$app/node_modules/.bin/vitest"
  PCT=100 run_log vitest_probe "$app" --all
  assert_rc 0 "a Vitest run at 100%"
  grep -qx "bin/test: 3 passed" "${LAST_LOG}" || die "the Vitest run did not count its tests"
  PCT=99.5 run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run below 100%"
  grep -qxE "bin/test: src/a.ts at 99.50 functions, .* \(need 100% each\); not covered: line 1, 2, 40, 51" "${LAST_LOG}" ||
    die "the Vitest run did not name the source below the bar and its uncovered lines"
  PCT=100 LISTED=other.test.ts run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run that leaves a test file out"
  grep -qF "Vitest never runs tests/a.test.ts" "${LAST_LOG}" || die "the Vitest run did not name the test file left out"
  PCT=100 LISTED=other.test.ts run_log vitest_probe "$app" --all -t one
  assert_rc 0 "a Vitest run told which tests to run"
  rm "$app/tests/a.test.ts"
  PCT=100 run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run with a source that has no test"
  grep -qF "no mirrored test for src/a.ts" "${LAST_LOG}" || die "the Vitest run did not name the source with no test"
}

run_tests test_vitest_files
