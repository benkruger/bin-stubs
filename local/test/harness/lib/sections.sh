#!/usr/bin/env bash

load apps gate

HELD_ONE="${HELD_ONE:-bin/test: coverage bar held on 1 source(s)}"

both_catch() {
  local what="$1" run want check=(leaf)
  [ "$2" = all ] || check=(leaf_only "$2")
  shift 2
  for run in --changed --force; do
    expect_fail "${check[@]}" ci "$run"
    for want in "$@"; do
      grep -qE -- "$want" "${LAST_LOG}" || die "${lang:?} ci $run did not name $what"
    done
  done
}

formatted_edit() { perl -pi -e 's/(\w+) \+ (\w+)/$2 + $1/' "$app/$SOURCE"; }

section_smoke() {
  local repo app saved
  committed_app
  expect_ok leaf ci
  grep -qE '^bin/ci: gate green \([^)]*\) — [1-9][0-9]* passed\.$' "${LAST_LOG}" || die "$lang did not count its passing tests on green"
  saved="$(passes_of "$repo")"
  expect_ok leaf ci
  [ ! -s "${LAST_LOG}" ] || die "$lang ci did not skip a tree it passed"
  formatted_edit
  expect_ok leaf ci --changed
  assert_eq "$(passes_of "$repo")" "$saved" "the passes $lang ci --changed left"
}

section_same_checks() {
  local repo app
  committed_app
  perl -pi -e 's/(\w+) \+ (\w+)/$1 - $2/' "$app/$SOURCE"
  both_catch "a failing test" test "step 'test' failed"
  put_back
  printf '%s\n' "${BROKEN:-(}" >>"$app/$SOURCE"
  both_catch "a source that does not parse" all "step 'format' failed" "step 'lint' failed" "step 'build' failed"
  [ -n "${EXTRA:-}" ] || return 0
  put_back
  printf '%s\n' "$EXTRA_BODY" >"$app/$EXTRA"
  both_catch "a source with no test" test "bin/test: no mirrored test for $EXTRA → "
  put_back
  rm "$app/$SOURCE"
  both_catch "a test whose source is gone" test "no source for test|step 'test' failed"
}

section_changed_lint() {
  local repo app
  committed_app
  mkdir -p "$app/$(dirname "$LINT")"
  printf '%s\n' "$LINT_BODY" >"$app/$LINT"
  expect_fail leaf_only lint ci --changed
  said "$LINT_FIND" "ci --changed did not lint a changed file"
  expect_fail leaf lint "$(dirname "$LINT")"
  said "$LINT_FIND" "lint given a folder did not lint the file in it"
}

section_twinless() {
  local repo app want="bin/test: no mirrored test for $EXTRA → $EXTRA_TWIN" named
  committed_app
  printf '%s\n' "$EXTRA_BODY" >"$app/$EXTRA"
  expect_fail leaf ci --changed
  said "$want" "ci --changed let a source with no test through"
  for named in "" "$EXTRA" "${EXTRA%%/*}"; do
    expect_fail leaf "test" ${named:+"$named"}
    said "$want" "test ${named:-given nothing} let a source with no test through"
  done
  rm "$app/$EXTRA"
  expect_ok leaf "test" "${TESTS##*/}"
  said "$HELD_ONE" "test given its tests' folder held none of their sources"
  printf 'notes\n' >"$app/notes.txt"
  expect_fail leaf "test" notes.txt
  said "bin/test: found no source or test in notes.txt" "test passed a named file that is neither a source nor a test"
}

section_deleted() {
  local repo app
  committed_app
  rm "$app/$TWIN"
  expect_fail leaf ci --changed
  said "bin/test: no mirrored test for $SOURCE → $TWIN" "ci --changed passed a deleted test whose source stays"
  put_back
  rm "$app/$SOURCE"
  expect_fail leaf ci --changed
  said "bin/test: no source for test $TWIN" "ci --changed passed a deleted source whose test stays"
}

section_deleted_note() {
  local repo app
  committed_app
  printf 'note\n' >"$app/notes.txt"
  save_all "a file to delete"
  rm "$app/notes.txt"
  expect_ok leaf ci --changed
  said "[4/4] test ✓" "ci --changed skipped its suite when only a deletion changed"
}

section_refusals() {
  local repo app script
  committed_app
  for script in ci format lint test; do
    run_log leaf "$script" --al
    assert_rc 2 "$lang $script given an unknown flag"
    said "bin/$script: unknown flag: --al" "$script did not name the flag it refused"
  done
  expect_ok leaf ci --changed
  [ ! -s "${LAST_LOG}" ] || die "$lang ci --changed ran its steps with nothing changed"
}

never_installed() { rm -f "$app"/*.lock; }

section_fresh() {
  local app run words
  app="$(new_repo)"
  keep "$app"
  seed_of "$app"
  never_installed
  for run in ci "ci --changed"; do
    read -r -a words <<<"$run"
    CI=1 expect_fail leaf "${words[@]}"
    said "gate RED (main) — packages are not installed (above)." "$run at the top of a fresh checkout did not ask for its packages"
  done
}

section_installs() {
  local app
  fresh_app
  never_installed
  expect_fail leaf "test"
  said "run bin/dependencies" "test ran without its packages"
  expect_ok leaf dependencies
  expect_ok leaf "test"
}

root_app() {
  repo="$(new_repo)"
  keep "$repo"
  app="$repo"
  seed_of "$app"
  installed "$app"
}

root_steps() {
  local own="$1" ext="$2" loose="$3" unlinted="$4" unbuilt="$5"
  add_app "$app/web" "$lang"
  printf '{ "name": "web", "private": true }\n' >"$app/web/package.json"
  printf '%s\n' "$loose" >"$app/web/loose.$ext"
  printf '%s\n' "$unlinted" >"$app/web/lint.$ext"
  printf '%s\n' "$unbuilt" >"$app/web/build.$ext"
  expect_ok leaf format --fix
  [ "$(cat "$app/web/loose.$ext")" = "$loose" ] || die "a root $lang app's format rewrote a sibling app's file"
  expect_ok leaf format
  expect_ok leaf lint
  expect_ok leaf build
  printf '%s\n' "$unbuilt" >"$app/$own/build.$ext"
  expect_fail leaf build
  grep -qE "(^|[ \"/])$own/build.$ext" "${LAST_LOG}" || die "a root $lang app's build skipped its own file"
  unsaid "web/build" "a root app's build checked a sibling app's file"
  rm "$app/$own/build.$ext"
  printf '%s\n' "$unlinted" >"$app/$own/lint.$ext"
  expect_fail leaf lint
  said "$own/lint.$ext" "a root app's lint skipped its own file"
  unsaid "web/lint" "a root app's lint checked a sibling app's file"
  rm "$app/$own/lint.$ext"
}

wrong_pin() {
  local pin="$app/$1" want
  want="${2:-1.0.0}"
  printf '%s\n' "$want" >"$pin"
  CI="" expect_fail leaf ci --force
  said "toolchain: " "ci did not enforce its toolchain pin"
  said "bin/ci: gate RED (main) — the toolchain does not match its pin (above)." "ci did not say its toolchain does not match"
  rm "$pin"
  CI="" expect_fail leaf ci --force
  said "toolchain: $1 is missing" "ci ran with no toolchain pin"
}

unsafe_case() {
  local tool="$1" name="$2" found="$3" stubs="$WORK/unsafe-stubs" run words
  saying "$stubs/$tool" "case \" \$* \" in" '  " audit "* | *" bundler-audit "*)' "    echo \"$found\"" '    exit 1' '    ;;' 'esac' \
    "exec \"$(command -v "$tool")\" \"\$@\""
  for run in ci "ci again" "ci --changed"; do
    [ "$run" != "ci --changed" ] || printf '\nMore.\n' >>"$app/README.md"
    read -r -a words <<<"${run% again}"
    PATH="$stubs:$PATH" expect_fail leaf "${words[@]}"
    said "bin/dependencies: $name found an unsafe package (above)" "bin/${words[*]} passed an unsafe package"
  done
}

changed_scope() {
  local idle="$1" more="$2" half="$3" half_body="$4" half_test="$5" half_test_body="$6"
  cp "$app/$TWIN" "$WORK/scope.keep"
  printf '%s\n' "$idle" >"$app/$TWIN"
  expect_fail leaf_only test ci --changed
  said "$SOURCE" "ci --changed let a changed test drop its source below the bar"
  printf '%s\n' "$half_body" >"$app/$half"
  printf '%s\n' "$half_test_body" >"$app/$half_test"
  cp "$WORK/scope.keep" "$app/$TWIN"
  save_all "a source below the bar"
  printf '%s\n' "$more" >"$app/$TWIN"
  expect_ok leaf_only test ci --changed
  cp "$WORK/scope.keep" "$app/$TWIN"
  printf '%s\n' "${half_body//0/-1}" >"$app/$half"
  expect_fail leaf_only test ci --changed
  said "bin/test: $half at " "ci --changed passed an edited source below the bar"
}

coverage_gap() {
  local body="$1" report="$2" named
  for named in "" "$SOURCE"; do
    expect_ok leaf "test" ${named:+"$named"}
    said "$HELD_ONE" "bin/test $named did not report holding its one source to the coverage bar"
  done
  printf '%s\n' "$body" >"$app/$SOURCE"
  both_catch "a source below its coverage bar" test "step 'test' failed" "$report"
}

stray_paths() {
  mkdir "$app/docs"
  printf 'notes\n' >"$app/docs/notes.txt"
  expect_fail leaf "test" docs
  said "bin/test: found no source or test in docs" "test passed a folder with nothing to test"
  rm -r "$app/docs"
  expect_fail leaf "test" nosuch
  said "bin/test: found no source or test in nosuch" "test did not name a mistyped test"
}

empty_twin() {
  cp "$app/$TWIN" "$WORK/twin.keep"
  printf '%s\n' "$1" >"$app/$TWIN"
  expect_fail leaf "test" "$TWIN"
  said "bin/test: $TWIN holds no test" "test passed a twin with no test in it"
  mv "$WORK/twin.keep" "$app/$TWIN"
}

orphan_test() {
  printf '%s\n' "$2" >"$app/$1"
  expect_fail leaf "test" "$1"
  said "bin/test: no source for test $1" "test passed a test with no source"
  rm "$app/$1"
}

twins_case() {
  local repo app named
  gate_repo
  cp "$BIN_STUBS/$1" "$app/bin/lib/twins.sh"
  mkdir -p "$app/src" "$app/tests"
  touch "$app/src/one.x" "$app/tests/one.x" "$app/notes.txt"
  gate_script "$app/bin/test" <<'EOF'
. "$here/lib/twins.sh"
is_source() { [[ "$1" == src/*.x ]]; }
is_test() { [[ "$1" == tests/*.x ]]; }
test_for_source() { echo "tests/${1#src/}"; }
source_for_test() { echo "src/${1#tests/}"; }
file_covs() { printf '%s\n' "$ROW"; }
pair_files "$@"
echo "run ${TWINS[*]-}"
hold_rows
end_run 0
EOF
  export ROW="3/3 stmts 2/2 branches"
  for named in src tests/one.x; do
    expect_ok "$app/bin/test" "$named"
    assert_eq "$(cat "${LAST_LOG}")" "run tests/one.x"$'\n'"$HELD_ONE" "a run on $named"
  done
  ROW="3/3 stmts 1/2 branches" expect_fail "$app/bin/test"
  said "bin/test: src/one.x at 3/3 stmts 1/2 branches (need 100/100)"
  ROW=missing expect_fail "$app/bin/test"
  said "bin/test: src/one.x has no coverage row (need 100%)"
  expect_fail "$app/bin/test" notes.txt
  assert_eq "$(cat "${LAST_LOG}")" "bin/test: found no source or test in notes.txt" "a run on a file that is neither"
  touch "$app/src/two.x" "$app/tests/three.x"
  expect_fail "$app/bin/test"
  said "bin/test: no mirrored test for src/two.x → tests/two.x"
  said "bin/test: no source for test tests/three.x → src/three.x"
  rm -r "$app/src" "$app/tests"
  expect_fail "$app/bin/test"
  assert_eq "$(cat "${LAST_LOG}")" $'run \nbin/test: found no source to hold at 100%' "a run on an app with no source"
}
