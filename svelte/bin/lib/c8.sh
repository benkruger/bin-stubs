#!/usr/bin/env bash

COVERAGE_DIR="$(tmp_dir)"

file_covs() {
  jq -r --arg real "$(pwd -P)" --arg logical "$PWD" '$ARGS.positional[] as $want
    | .[$real + "/" + $want] // .[$logical + "/" + $want]
    | if . == null then "missing"
      else "\(.functions.pct) \(.lines.pct) \(.branches.pct) \(.statements.pct)"
      end' "$COVERAGE_DIR/coverage-summary.json" --args "$@"
}

uncovered_lines() {
  jq -r --arg real "$(pwd -P)/$1" --arg logical "$PWD/$1" '(.[$real] // .[$logical] // empty) as $file
    | [($file.s | to_entries[] | select(.value == 0) | $file.statementMap[.key].start.line),
      ($file.f | to_entries[] | select(.value == 0) | $file.fnMap[.key].loc.start.line),
      ($file.b | to_entries[] | .key as $branch | .value | to_entries[] | select(.value == 0)
        | $file.branchMap[$branch].locations[.key].start.line)]
    | unique | map(select(. != null)) | select(length > 0)
    | "; not covered: line " + (.[:10] | join(", "))' "$COVERAGE_DIR/coverage-final.json"
}

hold_row() {
  local funcs lines branches stmts
  [ "$2" != "100 100 100 100" ] || return 0
  read -r funcs lines branches stmts <<<"$2"
  short "$1 at $funcs functions, $lines lines, $branches branches, $stmts statements (need 100% each)$(uncovered_lines "$1")"
}

one_source_each() {
  local twin name owners
  for twin in ${TWINS[@]+"${TWINS[@]}"}; do
    owners=()
    while IFS= read -r name; do
      if [ -f "$name" ] && is_source "$name" && [ "$(test_for_source "$name")" = "$twin" ]; then
        owners+=("$name")
      fi
    done < <(source_candidates "$twin" | awk '!seen[$0]++')
    [ "${#owners[@]}" -le 1 ] || short "$twin is the twin of ${owners[*]}; give each source its own test"
  done
}
