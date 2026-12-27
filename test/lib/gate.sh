#!/usr/bin/env bash

gate_repo() {
  local repo
  repo="$(new_repo)"
  mkdir -p "$repo/bin/_x/lib" "$repo/app"
  copy_dir "$BIN_STUBS/bin/lib" "$repo/bin/lib"
  printf '%s\n' "$repo"
}

gate_script() {
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\${BASH_SOURCE[0]}\")/../lib/start.sh\""
    cat
  } >"$1"
  chmod +x "$1"
}

test_start() {
  say "a language's script starts in the app it is given and stops on another toolchain, but not in CI"
  local repo app
  repo="$(gate_repo)"
  keep "$repo"
  app="$(cd "$repo/app" && pwd)"
  gate_script "$repo/bin/_x/show" <<'EOF'
printf "%s\n" "$PWD" "$root" "${here##*/}"
EOF
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/show"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' "$app" "$app" _x)" "where a script given an app starts"
  expect_ok "$repo/bin/_x/show"
  assert_eq "$(sed -n 2p "${LAST_LOG}")" "$(cd "$repo" && pwd)" "where a script given no app starts"
  printf '%s\n' '#!/usr/bin/env bash' 'toolchain_check() {' "  echo \"checked \${1##*/}\"" '  return 1' '}' \
    >"$repo/bin/_x/lib/toolchain.sh"
  gate_script "$repo/bin/_x/step" <<<$'toolchain_ready\necho ran'
  run_log env -u CI APP_DIR="$repo/app" "$repo/bin/_x/step"
  assert_rc 1 "a script on another toolchain"
  assert_eq "$(cat "${LAST_LOG}")" "checked app" "what a script on another toolchain did"
  expect_ok env CI=1 APP_DIR="$repo/app" "$repo/bin/_x/step"
  assert_eq "$(cat "${LAST_LOG}")" "ran" "what a script in CI did"
}

test_gate() {
  say "a language's ci runs its four steps, skips them until one of its own files changes, and fails without its packages"
  local repo step ran
  repo="$(gate_repo)"
  keep "$repo"
  ran="$WORK/ran"
  printf 'kept\n' >"$repo/app/kept.txt"
  printf '%s\n' '#!/usr/bin/env bash' 'toolchain_check() { return 0; }' "packages_check() { [ -f \"$WORK/packages\" ]; }" \
    >"$repo/bin/_x/lib/toolchain.sh"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/bin/_x/lib/inputs.sh"
  for step in format lint build test; do
    gate_script "$repo/bin/_x/$step" <<<"echo \"$step \$*\" >>\"$ran\""
  done
  gate_script "$repo/bin/_x/ci" <<'EOF'
. "$here/../lib/gate.sh"
TEST_FLAGS=(--all)
lang_changed_files() { changed_files --; }
is_source() { [ "$1" = untested.x ]; }
is_test() { return 1; }
is_stray_test() { return 1; }
test_for_source() { echo "$1.test"; }
tally() { echo "3 passed"; }
run_ci "$@"
EOF
  run_log env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  assert_rc 1 "a ci with no packages"
  grep -qx "bin/ci: gate RED (main) — packages are not installed (above)." "${LAST_LOG}" || die "a ci with no packages did not say so"
  [ ! -e "$ran" ] || die "a ci with no packages ran a step"
  : >"$WORK/packages"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  grep -qx "bin/ci: gate green (main) — 3 passed — sentinel written." "${LAST_LOG}" || die "a green ci did not say so"
  assert_eq "$(sort "$ran")" "$(printf '%s\n' 'build ' 'format --check --all' 'lint --all' 'test --all')" "the steps a ci ran"
  : >"$ran"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  [ ! -s "$ran" ] || die "a ci ran again with nothing changed"
  printf 'new\n' >"$repo/bin/_x/lib/new.sh"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci"
  [ -s "$ran" ] || die "a ci skipped after a file of its language changed"
  printf 'one\n' >"$repo/app/untested.x"
  printf 'more\n' >>"$repo/app/kept.txt"
  : >"$ran"
  expect_ok env APP_DIR="$repo/app" "$repo/bin/_x/ci" --changed
  assert_eq "$(sort "$ran")" \
    "$(printf '%s\n' 'build ' 'format --check kept.txt untested.x' 'lint kept.txt untested.x' 'test untested.x')" \
    "the steps a changed run ran, on a source with no test"
}

test_files() {
  say "a language's script lists the app's own files it is named, or all, or the changed ones"
  local repo
  repo="$(gate_repo)"
  keep "$repo"
  mkdir "$repo/web" "$repo/public"
  printf '{}\n' >"$repo/web/package.json"
  printf 'a\n' | tee "$repo/kept.txt" "$repo/web/other.txt" "$repo/public/data.txt" >"$repo/notes.md"
  git -C "$repo" add kept.txt
  printf 'new\n' >"$repo/new.txt"
  gate_script "$repo/bin/_x/format" <<'EOF'
is_text() { [[ "$1" == *.txt && "$1" != bin/* ]]; }
lang_changed_files() { echo new.txt; }
list_files is_text "$@"
only_authored
! check_only || echo checking
printf "%s\n" "${FILES[@]}"
EOF
  expect_ok "$repo/bin/_x/format" --all --check
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' checking new.txt kept.txt)" "the files --all lists"
  expect_ok "$repo/bin/_x/format" kept.txt notes.md web
  assert_eq "$(cat "${LAST_LOG}")" kept.txt "the files a script is named"
  expect_ok "$repo/bin/_x/format"
  assert_eq "$(cat "${LAST_LOG}")" new.txt "the files a script given none lists"
  run_log "$repo/bin/_x/format" --al
  assert_rc 2 "a flag no script takes"
  assert_eq "$(cat "${LAST_LOG}")" "bin/format: unknown argument: --al" "what a script says of a flag it does not take"
}

twins_repo() {
  repo="$(gate_repo)"
  keep "$repo"
  mkdir -p "$repo/app/src" "$repo/app/tests"
  touch "$repo/app/src/one.x" "$repo/app/tests/one.x"
  gate_script "$repo/bin/_x/test" <<'EOF'
. "$here/../lib/c8.sh"
is_source() { [[ "$1" == src/*.x ]]; }
is_test() { [[ "$1" == tests/*.x ]]; }
is_stray_test() { return 1; }
test_for_source() { echo "tests/${1#src/}"; }
source_for_test() { echo "src/${1#tests/}"; }
sources_of_twin() { source_for_test "$1"; }
read_words javascript "$@"
name_targets
collect_twins
printf 'run %s\n' "${TWINS[@]}"
printf '%s\n' "$SUMMARY" >"$COVERAGE_DIR/coverage-summary.json"
short=0
report_twins || short=1
one_source_each || short=1
hold_rows || short=1
exit "$short"
EOF
}

test_twins() {
  say "bin/test pairs each source with its test, and names a source with no test and a test with no source"
  local repo
  twins_repo
  run_log env APP_DIR="$repo/app" SUMMARY='{}' "$repo/bin/_x/test" src
  assert_eq "$(grep '^run ' "${LAST_LOG}")" "run tests/one.x" "the tests a named folder runs"
  touch "$repo/app/src/two.x" "$repo/app/tests/three.x"
  run_log env APP_DIR="$repo/app" SUMMARY='{}' "$repo/bin/_x/test" --all
  assert_rc 1 "a source and a test with no twin"
  grep -qxF "bin/test: no mirrored test for src/two.x → tests/two.x" "${LAST_LOG}" || die "a source with no test was not named"
  grep -qxF "bin/test: no source for test tests/three.x → src/three.x" "${LAST_LOG}" || die "a test with no source was not named"
}

test_c8() {
  say "a Node app's source passes at 100% and fails below it"
  local repo app summary
  twins_repo
  app="$(cd "$repo/app" && pwd)"
  summary="$(jq -n --arg file "$app/src/one.x" '{ pct: 100 } as $p | { ($file): { functions: $p, lines: $p, branches: $p, statements: $p } }')"
  expect_ok env APP_DIR="$app" SUMMARY="$summary" "$repo/bin/_x/test" --all
  run_log env APP_DIR="$app" SUMMARY="${summary//: 100/: 50}" "$repo/bin/_x/test" --all
  assert_rc 1 "a source below 100%"
  grep -qF "bin/test: src/one.x at 50.00 functions, 50.00 lines" "${LAST_LOG}" || die "a source below 100% was not named"
}
