#!/usr/bin/env bash

# shellcheck source=workspace.sh
. "${BASH_SOURCE[0]%/*}/workspace.sh"
# shellcheck source=playwright.sh
. "${BASH_SOURCE[0]%/*}/playwright.sh"
# shellcheck source=setup-files.sh
. "${BASH_SOURCE[0]%/*}/setup-files.sh"

has_own_test() {
  local top="$1"
  [ "$root_app" -eq 1 ] && is_app_dir "$PWD/$top"
}

owned_change() {
  local path="$1" top
  [ -f "$path" ] || return 1
  top="${path%%/*}"
  if [ "$top" != "$path" ] && has_own_test "$top"; then
    return 1
  fi
  return 0
}

file_covs() {
  jq -r --arg real "$(pwd -P)" --arg logical "$PWD" '. as $summary | $ARGS.positional[] as $want
    | first($summary | keys_unsorted[] | select(. == $real + "/" + $want or . == $logical + "/" + $want)) // null
    | if . == null then "missing"
      else $summary[.] | [.functions, .lines, .branches, .statements]
        | map(.pct * 100 | round | "\(. / 100 | floor).\(. % 100 | tostring | if length < 2 then "0" + . else . end)")
        | join(" ")
      end' "$covjson" --args "$@"
}

already() {
  local n="$1" t
  for t in "${required[@]+"${required[@]}"}"; do
    [ "$t" = "$n" ] && return 0
  done
  return 1
}

never_ran() {
  local results="$1"
  shift
  jq -r --arg real "$(pwd -P)" --arg logical "$PWD" '[.testResults[]?.name] as $ran | $ARGS.positional[]
    | select(($real + "/" + . | IN($ran[]) | not) and ($logical + "/" + . | IN($ran[]) | not))' "$results" --args "$@"
}

vitest_files() {
  local lang="$1" covdir
  shift
  SETUP_FILES="$(
    vitest_setup_files
    playwright_setup_files
  )"
  covdir="$(tmp_dir "bin-$lang-test")"
  split_arguments "$lang" "$@"
  all="$(split_all)"
  options=(${SPLIT_OPTIONS[@]+"${SPLIT_OPTIONS[@]}"})
  paths=()
  for arg in ${SPLIT_WORDS[@]+"${SPLIT_WORDS[@]}"}; do
    if [ -d "$arg" ]; then
      found=0
      while IFS= read -r path; do
        if [ -n "$path" ] && { is_source "$path" || is_test "$path" || is_stray_test "$path"; }; then
          paths+=("$path")
          found=1
        fi
      done < <(named_files "$arg")
      if [ "$found" -eq 0 ]; then
        echo "bin/test: $arg holds no source or test" >&2
        exit 1
      fi
    elif [ -e "$(selected_path "$arg")" ]; then
      paths+=("$arg")
    else
      options+=("$arg")
    fi
  done
  set -- ${paths[@]+"${paths[@]}"}

  filtered=0
  targets=()
  for arg in "$@"; do
    path="$(selected_path "$arg")"
    if ! is_source "$path" && ! is_test "$path" && ! is_stray_test "$path"; then
      echo "bin/test: $path is neither a source nor a test" >&2
      exit 1
    fi
    filtered=1
    if is_source "$path"; then
      twin="$(test_for_source "$path")"
      if [ ! -f "$twin" ]; then
        echo "bin/test: no mirrored test for $path → $twin" >&2
        exit 1
      fi
      arg="$twin"
    fi
    targets+=("$arg")
  done

  run=("$(node_bin vitest)" run --exclude 'e2e/**' --exclude '**/dist/**' --exclude '**/build/**'
    --exclude '**/coverage/**' --exclude '**/.venv/**' --exclude '**/target/**' --exclude '**/.build/**'
    --coverage --coverage.provider=v8
    --coverage.reporter=json-summary "--coverage.reportsDirectory=$covdir"
    --reporter=default --reporter=json "--outputFile.json=$covdir/results.json")
  root_app=0
  if [ "$(pwd -P)" = "$(git rev-parse --show-toplevel)" ]; then
    root_app=1
    run+=(--exclude '.worktrees/**')
    for dir in ./*/; do
      if [ -d "$dir" ] && is_app_dir "$dir"; then
        dir="${dir%/}"
        run+=(--exclude "${dir#./}/**")
      fi
    done
  fi
  if [ "$filtered" -eq 1 ]; then
    run+=(--coverage.thresholds.lines=0 --coverage.thresholds.branches=0
      --coverage.thresholds.functions=0 --coverage.thresholds.statements=0 --coverage.thresholds.100=false)
    for arg in "$@"; do
      arg="$(selected_path "$arg")"
      if is_test "$arg"; then
        arg="$(source_for_test "$arg")"
      fi
      if is_source "$arg" && [ -f "$arg" ]; then
        run+=("--coverage.include=$arg")
      fi
    done
  fi
  rc=0
  "${run[@]}" ${options[@]+"${options[@]}"} ${targets[@]+"${targets[@]}"} || rc=$?
  if [ "$rc" -ne 0 ]; then
    exit "$rc"
  fi
  covjson="$covdir/coverage-summary.json"

  required=()
  missing_mirror=()
  orphans=()
  strays=()
  tests=()

  if [ "$filtered" -eq 1 ]; then
    for arg in "$@"; do
      arg="$(selected_path "$arg")"
      if is_source "$arg"; then
        already "$arg" || required+=("$arg")
      elif is_test "$arg"; then
        src="$(source_for_test "$arg")"
        if [ -f "$src" ] && is_source "$src"; then
          already "$src" || required+=("$src")
        elif ! tests_a_setting "$arg"; then
          orphans+=("$arg → $src")
        fi
      elif is_stray_test "$arg"; then
        strays+=("$arg")
      fi
    done
  else
    if [ "$all" -eq 1 ]; then
      listing="$(git ls-files -z --cached --others --exclude-standard -- . | tr '\0' '\n')"
    else
      listing="$(lang_changed_files)"
    fi
    while IFS= read -r path; do
      [ -z "$path" ] && continue
      case "$path" in
        node_modules/* | .venv/* | */node_modules/* | */.venv/*)
          continue
          ;;
      esac
      owned_change "$path" || continue
      if is_source "$path"; then
        already "$path" || required+=("$path")
        mirror="$(test_for_source "$path")"
        if [ ! -f "$mirror" ]; then
          missing_mirror+=("$path → $mirror")
        fi
      elif is_test "$path"; then
        tests+=("$path")
        src="$(source_for_test "$path")"
        if [ -f "$src" ] && is_source "$src"; then
          already "$src" || required+=("$src")
        elif ! tests_a_setting "$path"; then
          orphans+=("$path → $src")
        fi
      elif is_stray_test "$path"; then
        strays+=("$path")
      fi
    done <<<"$listing"
  fi

  ratchet=0
  if [ -f "$covdir/results.json" ]; then
    todo="$(jq '.numTodoTests // 0' "$covdir/results.json")"
    if [ "$todo" -gt 0 ]; then
      echo "bin/test: $todo test(s) marked todo or given no body; write or delete them" >&2
      ratchet=1
    fi
    skipped="$(jq '.numPendingTests // 0' "$covdir/results.json")"
    if [ "${#options[@]}" -eq 0 ] && [ "$skipped" -gt 0 ]; then
      echo "bin/test: $skipped test(s) skipped; make them run or delete them" >&2
      ratchet=1
    fi
    if [ "$all" -eq 1 ] && [ "${#options[@]}" -eq 0 ]; then
      while IFS= read -r msg; do
        case "/$msg" in
          */dist/* | */build/* | */coverage/* | */.venv/* | */target/* | */.build/*)
            echo "bin/test: $msg is in a folder kept for build output, which bin/test does not run; move it" >&2
            ;;
          *) echo "bin/test: Vitest never ran $msg; remove the setting that leaves it out" >&2 ;;
        esac
        ratchet=1
      done < <(never_ran "$covdir/results.json" ${tests[@]+"${tests[@]}"})
    fi
  fi
  shared_twins=""
  for src in "${required[@]+"${required[@]}"}"; do
    twin="$(test_for_source "$src")"
    [ -f "$twin" ] || continue
    case $'\n'"$shared_twins"$'\n' in
      *$'\n'"$twin"$'\n'*) continue ;;
    esac
    owners="$(sources_of_twin "$twin")"
    if [ "$(printf '%s\n' "$owners" | wc -l | tr -d ' ')" -gt 1 ]; then
      shared_twins+="$twin"$'\n'
      echo "bin/test: $twin is the twin of $(printf '%s\n' "$owners" | paste -sd ' ' -); give each source its own test" >&2
      ratchet=1
    fi
  done
  for msg in "${missing_mirror[@]+"${missing_mirror[@]}"}"; do
    echo "bin/test: no mirrored test for $msg" >&2
    ratchet=1
  done
  for msg in "${orphans[@]+"${orphans[@]}"}"; do
    echo "bin/test: no source for test $msg" >&2
    ratchet=1
  done
  for msg in "${strays[@]+"${strays[@]}"}"; do
    echo "bin/test: $msg is not a twin test (tests/<path>.test.<ext>)" >&2
    ratchet=1
  done

  covs=()
  if [ "${#required[@]}" -gt 0 ]; then
    rows="$(file_covs "${required[@]}")"
    while IFS= read -r row; do
      covs+=("$row")
    done <<<"$rows"
  fi

  i=0
  unmeasured=0
  for src in "${required[@]+"${required[@]}"}"; do
    cov="${covs[$i]:-}"
    i=$((i + 1))
    if [ ! -f "$src" ]; then
      echo "bin/test: $src is required at 100% but is missing" >&2
      ratchet=1
      continue
    fi
    if [ "$cov" = "missing" ] && is_setup_file "$src"; then
      unmeasured=$((unmeasured + 1))
      continue
    fi
    if [ "$cov" = "missing" ]; then
      [ -n "${include+set}" ] || include="$(vitest_coverage_include)"
      if [ -n "$include" ] && [ ! -L "$src" ]; then
        echo "bin/test: $(no_coverage "$src"); check coverage.include ($include) in the app's Vitest config" >&2
      else
        echo "bin/test: $(no_coverage "$src")" >&2
      fi
      ratchet=1
      continue
    fi
    read -r funcs lines branches stmts <<<"$cov"
    if [ "$cov" != "100.00 100.00 100.00 100.00" ]; then
      echo "bin/test: $src at $funcs functions, $lines lines, $branches branches, $stmts statements (need 100% each)" >&2
      ratchet=1
    fi
  done

  if [ "$all" -eq 1 ] && ! playwright_held is_test; then
    ratchet=1
  fi
  if [ "$all" -eq 1 ] && [ "${#required[@]}" -eq 0 ]; then
    echo "bin/test: --all found no source to hold at 100%" >&2
    ratchet=1
  fi
  if [ "$ratchet" -ne 0 ]; then
    exit 1
  fi
  echo "bin/test: coverage bar held on $((${#required[@]} - unmeasured)) source(s)"
  passed="$(jq -r '.numPassedTests // empty' "$covdir/results.json" 2>/dev/null)" || passed=""
  [ -z "$passed" ] || echo "bin/test: $passed passed"
}
