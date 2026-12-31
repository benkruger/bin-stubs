#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

formatted() { grep -q "a + b" "$app/$SOURCE"; }

unformat() { perl -pi -e 's/ \+ /+/' "$app/$SOURCE"; }

section_left_out() {
  local repo app
  committed_app
  doubling "src/double.$EXT"
  doubling_twin "tests/double.test.$EXT" "../src/double"
  save_all "a second source"
  leave_out "tests/double.test.$EXT"
  both_catch "a test a setting leaves out" test \
    "Vitest never runs tests/double\.test\.$EXT; remove the setting that leaves it out"
}

section_colour() {
  local app
  committed_app
  FORCE_COLOR=1 expect_ok leaf_only test ci --force
  grep -qE '^bin/ci: gate green \([^)]*\) — [1-9][0-9]* passed\.$' "${LAST_LOG}" ||
    die "$lang did not count its passing tests when Vitest prints in colour"
}

section_sentinels() {
  local repo app saved
  fresh_app
  rm -rf "$app/node_modules"
  expect_fail leaf ci
  said "run bin/dependencies" "ci ran without its packages"
  expect_ok leaf dependencies
  cp "$app/package-lock.json" "$WORK/lock.keep"
  jq '.packages |= with_entries(if .key | startswith("node_modules/") then .value.version = "99.0.0" else . end)' \
    "$WORK/lock.keep" >"$app/package-lock.json"
  expect_fail leaf "test"
  said "node_modules does not match package-lock.json; run bin/dependencies" "test ran on packages its lockfile does not pin"
  mv "$WORK/lock.keep" "$app/package-lock.json"
  expect_ok leaf ci
  npm_config_registry=http://127.0.0.1:1/ expect_ok leaf ci
  [ ! -s "${LAST_LOG}" ] || die "$lang ci ran again with nothing changed"
  printf 'sibling\n' >"$repo/NOTES.txt"
  expect_ok leaf ci
  [ ! -s "${LAST_LOG}" ] || die "$lang ci ran again after an edit outside its folder"
  printf '\n' >>"$app/bin/build"
  expect_ok leaf ci
  said "gate green" "ci kept its saved pass after its own script changed"
  saved="$(passes_of "$repo")"
  idle_test red 0 >"$app/tests/red.test.ts"
  expect_fail leaf ci
  said "[4/4] test ✗" "ci passed a failing test"
  assert_eq "$(passes_of "$repo")" "$saved" "the passes after a failing $lang ci"
}

section_test_warnings() {
  local app warning
  committed_app
  for warning in '"the call is slow"' '"a leak", "MaxListenersExceededWarning"' '"old", "DeprecationWarning"'; do
    warning_test "$warning"
    expect_fail leaf_only test ci --force
    said "step 'test' printed a warning" "ci passed a test that warned $warning"
    grep -qE "^\(node:[0-9]+\) (MaxListenersExceeded|Deprecation)?Warning: (the call is slow|a leak|old)$" "${LAST_LOG}" ||
      die "$lang ci did not show the warning $warning"
  done
  expect_fail leaf_only test ci --changed
  said "step 'test' printed a warning" "ci --changed passed a test that warned"
  warning_test '"new", "ExperimentalWarning"'
  expect_ok leaf_only test ci --force
  NO_COLOR=1 FORCE_COLOR=1 expect_ok leaf_only test ci --changed
}

warning_test() {
  git -C "$app" checkout -q -- "$TWIN"
  printf '%s\n' '' 'test("warns", () => {' "  Reflect.get(globalThis, \"process\").emitWarning($1);" '});' >>"$app/$TWIN"
}

section_child_warnings() {
  local app
  committed_app
  child_test pipe 'if (!said.includes("the flag is old")) throw new Error(said);'
  expect_ok leaf_only test ci --force
  child_test inherit 'if (said) throw new Error(said);'
  expect_fail leaf_only test ci --force
  said "step 'test' printed a warning" "ci passed a child's warning no test caught"
}

child_test() {
  git -C "$app" checkout -q -- "$TWIN"
  printf '%s\n' '' 'test("the command warns about its old flag", () => {' \
    "  const code = 'process.stderr.write(process.env.NODE_OPTIONS ?? \"\"); process.emitWarning(\"the flag is old\")';" \
    '  const { spawnSync } = Reflect.get(globalThis, "process").getBuiltinModule("node:child_process");' \
    "  const run = spawnSync(\"node\", [\"-e\", code], { encoding: \"utf8\", stdio: \"$1\" });" \
    '  const said = run.stderr ?? "";' \
    '  if (said && !said.startsWith("(node:")) throw new Error(said);' "  $2" '});' >>"$app/$TWIN"
}

section_build_warnings() {
  local app warning
  committed_app
  for warning in "echo npm warn planted" "echo Warning: planted" "node -e \"process.emitWarning('planted')\""; do
    npm_set "scripts.build=$warning"
    expect_fail leaf_only build ci --force
    said "step 'build' printed a warning" "ci passed a build that printed: $warning"
  done
}

section_changed() {
  local repo app
  committed_app
  unformat
  expect_fail leaf format "${SOURCE%/*}"
  ! formatted || die "$lang format rewrote a file in the folder it was given"
  expect_fail leaf ci --changed
  said "step 'format' failed" "ci --changed passed unformatted code"
  ! formatted || die "$lang ci --changed rewrote unformatted code"
  assert_eq "$(grep -E '^bin/ci: \[[1-4]/4\] ' "${LAST_LOG}" | awk '{print $2, $3}')" \
    $'[1/4] format\n[2/4] lint\n[3/4] build\n[4/4] test' "$lang ci --changed step order"
  save_all "$lang unformatted"
  idle_test red 0 >"$app/tests/red.test.ts"
  expect_fail leaf ci --force
  said "step 'format' failed" "ci passed a committed unformatted file"
  said "step 'test' failed" "ci stopped at its first failing step"
  ! formatted || die "$lang ci rewrote a committed file"
  expect_ok leaf format --fix
  formatted || die "$lang format --fix did not rewrite the source"
}

section_step_args() {
  local repo app step saved args_log="$WORK/step-args"
  committed_app
  for step in format lint test; do
    cp "$app/bin/$step" "$WORK/$step.keep"
    saying "$app/bin/$step" "printf '%s:%s\\n' $step \"\$*\" >>\"$args_log\"" "$(tail -n +2 "$WORK/$step.keep")"
  done
  save_all "log each step"
  expect_ok leaf ci
  saved="$(passes_of "$repo")"
  : >"$args_log"
  formatted_edit
  PATH="$(listing_counter):$PATH" LISTING_LOG="$WORK/listings" expect_ok leaf ci --changed
  assert_eq "$(LC_ALL=C sort "$args_log")" $'format:--changed '"$SOURCE"$'\nlint:--changed '"$SOURCE"$'\ntest:--changed '"$SOURCE" \
    "what $lang ci --changed gave each step"
  assert_eq "$(sort "$WORK/listings" | tr '\n' ' ')" "diff others " "the times $lang ci --changed listed the changed files"
  assert_eq "$(passes_of "$repo")" "$saved" "the passes after $lang ci --changed"
  expect_ok leaf ci
  said "gate green" "plain ci skipped after ci --changed"
}

listing_counter() {
  saying "$WORK/listing-counter/git" "case \" \$* \" in" "  *\" diff \"*) printf 'diff\\n' >>\"\$LISTING_LOG\" ;;" \
    "  *\" ls-files -z --others --exclude-standard -- . \"*) printf 'others\\n' >>\"\$LISTING_LOG\" ;;" 'esac' \
    "exec \"$(command -v git)\" \"\$@\""
  printf '%s\n' "$WORK/listing-counter"
}

section_committed() {
  local repo app
  committed_app
  plant "$LINT" "$LINT_BODY"
  save_all "lint plant"
  expect_fail leaf_only lint ci --force
  said "$LINT_FIND" "ci did not lint a committed file"
  plant "$EXTRA" "$EXTRA_BODY"
  save_all "source plant"
  expect_fail leaf_only test ci --force
  said "no mirrored test for $EXTRA" "ci did not test a committed source"
}

section_moved() {
  local repo app
  committed_app
  mv "$app/$SOURCE" "$app/${SOURCE%.ts}.tsx"
  expect_ok leaf ci --changed
  put_back
  rm "$app/README.md"
  expect_ok leaf ci --changed
  said "[4/4] test ✓" "ci --changed skipped its steps when only a deletion changed"
  put_back
  doubling "src/my page.ts"
  doubling_twin "tests/my page.test.ts" "../src/my page"
  save_all "a source with a space in its name"
  git -C "$app" mv "src/my page.ts" "src/our page.ts"
  expect_fail leaf ci --changed
  said "bin/test: no source for test tests/my page.test.ts" "ci --changed passed a test its renamed source left behind"
  git -C "$app" mv "tests/my page.test.ts" "tests/our page.test.ts"
  doubling_twin "tests/our page.test.ts" "../src/our page"
  expect_ok leaf ci --changed
  said "[4/4] test ✓" "ci --changed ran no test after a rename"
}

run_sections smoke same_checks left_out colour sentinels test_warnings child_warnings build_warnings \
  changed step_args committed changed_lint twinless deleted moved
