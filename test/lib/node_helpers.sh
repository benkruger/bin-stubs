#!/usr/bin/env bash

gated_kind() {
  bash -c 'UNGATED_NAMES=(.nvmrc); UNGATED_PATHS=(data/raw); . "$1"; cd "$2"; shift 2
    for path in "$@"; do
      if is_ungated "$path"; then echo "$path ungated"; elif is_bash_script "$path"; then echo "$path bash"; else echo "$path gated"; fi
    done' _ "$BIN_STUBS/bin/lib/gated.sh" "$@"
}

test_gated() {
  say "bin/lint holds every file to its linter but bash scripts and the files it names"
  local dir="$WORK/gated"
  mkdir -p "$dir/data" "$dir/app"
  : >"$dir/app/.nvmrc"
  : >"$dir/data/raw"
  : >"$dir/a.sh"
  printf '%s\n' '#!/usr/bin/env bash' >"$dir/deploy"
  printf 'plain text\n' >"$dir/notes.txt"
  assert_eq "$(gated_kind "$dir" app/.nvmrc data/raw a.sh deploy notes.txt | tr '\n' ' ')" \
    "app/.nvmrc ungated data/raw ungated a.sh bash deploy bash notes.txt gated " "what bin/lint does with each file"
}

eslint_probe() {
  PATH="$1:$PATH" bash -c '. "$1"; . "$2"; eslint_files a.ts 2>&1' _ "$BIN_STUBS/bin/lib/tmp.sh" "$BIN_STUBS/bin/lib/eslint.sh"
}

data_kind() {
  bash -c '. "$1"; cd "$2"; shift 2
    for path in "$@"; do if is_data "$path"; then echo "$path data"; else echo "$path code"; fi; done' \
    _ "$BIN_STUBS/bin/lib/gated.sh" "$@"
}

test_data_files() {
  say "bin/lint counts a binary file and what sits in public/ or e2e/fixtures/ as data, and no source as data"
  local dir="$WORK/data" name
  mkdir -p "$dir/public" "$dir/e2e/fixtures" "$dir/src" "$dir/tests"
  for name in public/robots.txt e2e/fixtures/a.csv public/app.js src/notes.txt tests/copy-list; do
    printf 'text\n' >"$dir/$name"
  done
  : >"$dir/src/empty"
  printf '\000\001' >"$dir/src/logo.png"
  printf '\000\001' >"$dir/src/odd.ts"
  assert_eq "$(data_kind "$dir" public/robots.txt e2e/fixtures/a.csv src/logo.png public/app.js src/notes.txt src/empty src/odd.ts \
    tests/copy-list |
    tr '\n' ' ')" "public/robots.txt data e2e/fixtures/a.csv data src/logo.png data public/app.js code src/notes.txt code \
src/empty code src/odd.ts code tests/copy-list data " "which files are data"
}

test_eslint_files() {
  say "the shared ESLint run prints what no tool checks first and fails when ESLint does"
  local stubs="$WORK/node-stub"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'echo finding' 'echo crash >&2' 'echo unchecked >&3' "exit \"\$NODE_RC\"" >"$stubs/node"
  chmod +x "$stubs/node"
  NODE_RC=2 run_log eslint_probe "$stubs"
  assert_rc 1 "an ESLint run that fails"
  assert_eq "$(tr '\n' ' ' <"${LAST_LOG}")" "unchecked finding crash " "the order the ESLint run printed in"
  NODE_RC=0 run_log eslint_probe "$stubs"
  assert_rc 0 "an ESLint run that passes"
}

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
  esac
done
jq -n --arg file "$PWD/src/a.ts" --argjson pct "$PCT" '{($file): ({pct: $pct} as $p | {functions: $p, lines: $p, branches: $p, statements: $p})}' \
  >"$dir/coverage-summary.json"
printf '{"numPassedTests": 3}\n' >"$dir/results.json"
EOF
  chmod +x "$app/node_modules/.bin/vitest"
  PCT=100 run_log vitest_probe "$app" --all
  assert_rc 0 "a Vitest run at 100%"
  grep -qx "bin/test: 3 passed" "${LAST_LOG}" || die "the Vitest run did not count its tests"
  PCT=99.5 run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run below 100%"
  grep -qF "src/a.ts at 99.50 functions" "${LAST_LOG}" || die "the Vitest run did not name the source below the bar"
  rm "$app/tests/a.test.ts"
  PCT=100 run_log vitest_probe "$app" --all
  assert_rc 1 "a Vitest run with a source that has no test"
  grep -qF "no mirrored test for src/a.ts" "${LAST_LOG}" || die "the Vitest run did not name the source with no test"
}

data_plants() {
  mkdir -p "$1/public" "$1/e2e/fixtures" "$1/src/pages"
  printf '\000\001' >"$1/public/favicon.ico"
  printf '\000\001' >"$1/src/logo.png"
  printf 'User-agent: *\n' >"$1/public/robots.txt"
  printf 'name,rate\n' >"$1/e2e/fixtures/roster.csv"
  printf 'plain text\n' >"$1/src/pages/notes.txt"
}

data_checked() {
  ! grep -qE "favicon\.ico|logo\.png|robots\.txt|roster\.csv" "${LAST_LOG}" || die "$2 lint failed a file that is not code"
  grep -q "src/pages/notes.txt: no formatter" "${LAST_LOG}" || die "$2 lint let a text file among the sources through"
  rm -r "$1/public" "$1/e2e" "$1/src/pages" "$1/src/logo.png"
}

html_page() {
  local app="$1" lang="$2"
  printf '%s\n' '<!doctype html>' '<html lang="en">' '  <head>' '    <title>App</title>' '  </head>' '  <body></body>' '</html>' \
    >"$app/index.html"
  expect_ok leaf "$app" "$lang" lint index.html
  expect_ok leaf "$app" "$lang" format --check index.html
  expect_ok leaf "$app" "$lang" lint --all
  rm "$app/index.html"
}
