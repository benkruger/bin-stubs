#!/usr/bin/env bash

# shellcheck source=../lib/twins.sh
. "${BASH_SOURCE[0]%/*}/twins.sh"

COVERAGE_DIR="$(tmp_dir bin-node-test)"

missing_row() {
  echo "bin/test: $(no_coverage "$1")" >&2
  return 1
}

file_covs() {
  jq -r --arg real "$(pwd -P)" --arg logical "$PWD" '. as $summary | $ARGS.positional[] as $want
    | first($summary | keys_unsorted[] | select(. == $real + "/" + $want or . == $logical + "/" + $want)) // null
    | if . == null then "missing"
      else $summary[.] | [.functions, .lines, .branches, .statements]
        | map(.pct * 100 | round | "\(. / 100 | floor).\(. % 100 | tostring | if length < 2 then "0" + . else . end)")
        | join(" ")
      end' "$COVERAGE_DIR/coverage-summary.json" --args "$@"
}

hold_row() {
  local src="$1" cov="$2" funcs lines branches stmts
  if [ "$cov" = "missing" ]; then
    missing_row "$src"
    return
  fi
  [ "$cov" != "100.00 100.00 100.00 100.00" ] || return 0
  read -r funcs lines branches stmts <<<"$cov"
  echo "bin/test: $src at $funcs functions, $lines lines, $branches branches, $stmts statements (need 100% each)$(uncovered_lines "$COVERAGE_DIR" "$src")" >&2
  return 1
}

sources_of_twin() {
  local name
  while IFS= read -r name; do
    if [ -f "$name" ] && is_source "$name" && [ "$(test_for_source "$name")" = "$1" ] &&
      ! in_sibling_app "$name"; then
      printf '%s\n' "$name"
    fi
  done < <(source_candidates "$1" | awk '!seen[$0]++')
}

one_source_each() {
  local src twin owners shared=()
  for src in ${REQUIRED[@]+"${REQUIRED[@]}"}; do
    twin="$(test_for_source "$src")"
    [ -f "$twin" ] || continue
    ! listed "$twin" ${shared[@]+"${shared[@]}"} || continue
    owners="$(sources_of_twin "$twin")"
    if [ "$(printf '%s\n' "$owners" | wc -l | tr -d ' ')" -gt 1 ]; then
      shared+=("$twin")
      echo "bin/test: $twin is the twin of $(printf '%s\n' "$owners" | paste -sd ' ' -); give each source its own test" >&2
    fi
  done
  [ "${#shared[@]}" -eq 0 ]
}
