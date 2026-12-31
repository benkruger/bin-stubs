#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load gate

test_c8() {
  say "a Node app's source passes at 100%, and below it fails with the lines no test ran"
  local app summary
  gate_repo
  cp "$BIN_STUBS/typescript/bin/lib/c8.sh" "$app/bin/lib/"
  mkdir "$app/src"
  touch "$app/src/one.x"
  gate_script "$app/bin/test" <<'EOF'
. "$here/lib/twins.sh"
. "$here/lib/c8.sh"
is_source() { [[ "$1" == src/*.x ]]; }
is_test() { return 1; }
test_for_source() { echo "$1"; }
printf '%s\n' "$SUMMARY" >"$COVERAGE_DIR/coverage-summary.json"
jq -n --arg file "$PWD/src/one.x" '{($file): {s: ([range(12)] | map({key: "\(.)", value: (. % 12)}) | from_entries | .["1"] = 0),
  statementMap: ([range(12)] | map({key: "\(.)", value: {start: {line: (. + 1)}}}) | from_entries),
  f: {"0": 0}, fnMap: {"0": {loc: {start: {line: 40}}}}, b: {"0": [1, 0]},
  branchMap: {"0": {locations: [{start: {line: 50}}, {start: {line: 51}}]}}}}' >"$COVERAGE_DIR/coverage-final.json"
pair_files "$@"
hold_rows
end_run 0
EOF
  summary="$(jq -n --arg file "$app/src/one.x" '{ pct: 100 } as $p | { ($file): { functions: $p, lines: $p, branches: $p, statements: $p } }')"
  expect_ok env SUMMARY="$summary" "$app/bin/test"
  expect_fail env SUMMARY="${summary//: 100/: 50}" "$app/bin/test"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/test: src/one.x at 50 functions, 50 lines, 50 branches, 50 statements (need 100% each); not covered: line 1, 2, 40, 51" \
    "what a source below 100% is told"
}

run_tests test_c8
