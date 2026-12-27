#!/usr/bin/env bash

# shellcheck source=../lib/c8.sh
. "${BASH_SOURCE[0]%/*}/c8.sh"
# shellcheck source=workspace.sh
. "${BASH_SOURCE[0]%/*}/workspace.sh"
# shellcheck source=playwright.sh
. "${BASH_SOURCE[0]%/*}/playwright.sh"
# shellcheck source=setup-files.sh
. "${BASH_SOURCE[0]%/*}/setup-files.sh"

UNMEASURED=0

stray() {
  echo "bin/test: $1 is not a twin test (tests/<path>.test.<ext>)" >&2
}

missing_row() {
  local src="$1"
  if is_setup_file "$src"; then
    UNMEASURED=$((UNMEASURED + 1))
    return 0
  fi
  echo "bin/test: $(no_coverage "$src")" >&2
  return 1
}

app_tests() {
  local path
  git ls-files -z --cached --others --exclude-standard -- . | tr '\0' '\n' | while IFS= read -r path; do
    if is_test "$path" && [ -f "$path" ] && ! in_sibling_app "$path"; then
      printf '%s\n' "$path"
    fi
  done
}

every_test_runs() {
  local listed="$COVERAGE_DIR/listed.json" left path
  [ "${#OPTIONS[@]}" -eq 0 ] || return 0
  "$(node_bin vitest)" list --filesOnly "--json=$listed" "$@" || return 1
  left="$(app_tests | jq -Rr --arg real "$(pwd -P)" --arg logical "$PWD" --slurpfile listed "$listed" '[$listed[0][].file] as $runs
    | select(($real + "/" + . | IN($runs[]) | not) and ($logical + "/" + . | IN($runs[]) | not))')" || return 1
  [ -n "$left" ] || return 0
  while IFS= read -r path; do
    echo "bin/test: Vitest never runs $path; remove the setting that leaves it out" >&2
  done <<<"$left"
  return 1
}

settings_held() {
  local short=0
  checks_settings || return 0
  every_test_runs "$@" || short=1
  playwright_held || short=1
  return "$short"
}

vitest_files() {
  local lang="$1" dir src passed run left_out rc=0 ratchet=0
  shift
  SETUP_FILES="$(
    vitest_setup_files
    playwright_setup_files
  )"
  read_words "$lang" "$@"
  name_targets
  collect_twins

  left_out=(--exclude 'e2e/**' --exclude '**/dist/**' --exclude '**/build/**' --exclude '**/coverage/**')
  if at_repo_root; then
    left_out+=(--exclude '.worktrees/**')
  fi
  while IFS= read -r dir; do
    left_out+=(--exclude "$dir/**")
  done < <(sibling_apps)
  if only_settings; then
    settings_held "${left_out[@]}" || exit 1
    return 0
  fi

  run=("$(node_bin vitest)" run "${left_out[@]}" --coverage --coverage.provider=v8
    --coverage.reporter=json-summary --coverage.reporter=json "--coverage.reportsDirectory=$COVERAGE_DIR"
    --reporter=default --reporter=json "--outputFile.json=$COVERAGE_DIR/results.json")
  if [ "${#PATHS[@]}" -gt 0 ]; then
    run+=(--coverage.thresholds.lines=0 --coverage.thresholds.branches=0
      --coverage.thresholds.functions=0 --coverage.thresholds.statements=0 --coverage.thresholds.100=false)
    for src in ${REQUIRED[@]+"${REQUIRED[@]}"}; do
      run+=("--coverage.include=$src")
    done
  fi
  "${run[@]}" ${OPTIONS[@]+"${OPTIONS[@]}"} ${TARGETS[@]+"${TARGETS[@]}"} || rc=$?
  if [ "$rc" -ne 0 ]; then
    exit "$rc"
  fi

  settings_held "${left_out[@]}" || ratchet=1
  one_source_each || ratchet=1
  report_twins || ratchet=1
  hold_rows || ratchet=1
  if all_files && [ "${#REQUIRED[@]}" -eq 0 ]; then
    echo "bin/test: --all found no source to hold at 100%" >&2
    ratchet=1
  fi
  if [ "$ratchet" -ne 0 ]; then
    exit 1
  fi
  echo "bin/test: coverage bar held on $((${#REQUIRED[@]} - UNMEASURED)) source(s)"
  passed="$(jq .numPassedTests "$COVERAGE_DIR/results.json")"
  echo "bin/test: $passed passed"
}
