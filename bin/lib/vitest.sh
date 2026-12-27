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

never_ran() {
  local results="$1"
  shift
  jq -r --arg real "$(pwd -P)" --arg logical "$PWD" '[.testResults[]?.name] as $ran | $ARGS.positional[]
    | select(($real + "/" + . | IN($ran[]) | not) and ($logical + "/" + . | IN($ran[]) | not))' "$results" --args "$@"
}

every_test_ran() {
  local path short=0
  [ "${#OPTIONS[@]}" -eq 0 ] && all_files || return 0
  while IFS= read -r path; do
    echo "bin/test: Vitest never ran $path; remove the setting that leaves it out" >&2
    short=1
  done < <(never_ran "$COVERAGE_DIR/results.json" ${TWINS[@]+"${TWINS[@]}"})
  return "$short"
}

vitest_files() {
  local lang="$1" dir src passed run rc=0 ratchet=0
  shift
  SETUP_FILES="$(
    vitest_setup_files
    playwright_setup_files
  )"
  read_words "$lang" "$@"
  name_targets
  collect_twins

  run=("$(node_bin vitest)" run --exclude 'e2e/**' --exclude '**/dist/**' --exclude '**/build/**'
    --exclude '**/coverage/**' --coverage --coverage.provider=v8
    --coverage.reporter=json-summary --coverage.reporter=json "--coverage.reportsDirectory=$COVERAGE_DIR"
    --reporter=default --reporter=json "--outputFile.json=$COVERAGE_DIR/results.json")
  if at_repo_root; then
    run+=(--exclude '.worktrees/**')
  fi
  while IFS= read -r dir; do
    run+=(--exclude "$dir/**")
  done < <(sibling_apps)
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

  every_test_ran || ratchet=1
  one_source_each || ratchet=1
  report_twins || ratchet=1
  hold_rows || ratchet=1
  if all_files && ! playwright_held; then
    ratchet=1
  fi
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
