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
  [ -n "${include+set}" ] || include="$(vitest_coverage_include)"
  if [ -n "$include" ] && [ ! -L "$src" ]; then
    echo "bin/test: $(no_coverage "$src"); check coverage.include ($include) in the app's Vitest config" >&2
  else
    echo "bin/test: $(no_coverage "$src")" >&2
  fi
  return 1
}

never_ran() {
  local results="$1"
  shift
  jq -r --arg real "$(pwd -P)" --arg logical "$PWD" '[.testResults[]?.name] as $ran | $ARGS.positional[]
    | select(($real + "/" + . | IN($ran[]) | not) and ($logical + "/" + . | IN($ran[]) | not))' "$results" --args "$@"
}

every_test_ran() {
  local results="$COVERAGE_DIR/results.json" todo skipped msg short=0
  [ -f "$results" ] || return 0
  todo="$(jq '.numTodoTests // 0' "$results")"
  if [ "$todo" -gt 0 ]; then
    echo "bin/test: $todo test(s) marked todo or given no body; write or delete them" >&2
    short=1
  fi
  [ "${#OPTIONS[@]}" -eq 0 ] || return "$short"
  skipped="$(jq '.numPendingTests // 0' "$results")"
  if [ "$skipped" -gt 0 ]; then
    echo "bin/test: $skipped test(s) skipped; make them run or delete them" >&2
    short=1
  fi
  all_files || return "$short"
  while IFS= read -r msg; do
    case "/$msg" in
      */dist/* | */build/* | */coverage/* | */.venv/* | */target/* | */.build/*)
        echo "bin/test: $msg is in a folder kept for build output, which bin/test does not run; move it" >&2
        ;;
      *) echo "bin/test: Vitest never ran $msg; remove the setting that leaves it out" >&2 ;;
    esac
    short=1
  done < <(never_ran "$results" ${TWINS[@]+"${TWINS[@]}"})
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
    --exclude '**/coverage/**' --exclude '**/.venv/**' --exclude '**/target/**' --exclude '**/.build/**'
    --coverage --coverage.provider=v8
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
  if all_files && ! playwright_held is_test; then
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
  passed="$(jq -r '.numPassedTests // empty' "$COVERAGE_DIR/results.json" 2>/dev/null)" || passed=""
  [ -z "$passed" ] || echo "bin/test: $passed passed"
}
