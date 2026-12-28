#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load changed_ci ci_plants inputs language node_gate plants same_checks seeds

section_changed_ci() {
  local repo app src bin step args_log saved step_lines
  committed_app
  src="$(source_of "$lang")"
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci --changed passed unformatted code"
  formatted "$app" "$lang" && die "$lang ci --changed rewrote unformatted code"
  step_lines="$(grep -E '^bin/ci: \[[1-4]/4\] ' "${LAST_LOG}" | awk '{print $2, $3}')"
  assert_eq "$step_lines" "$(printf '%s\n' '[1/4] format' '[2/4] lint' '[3/4] build' '[4/4] test')" \
    "$lang ci --changed step order"
  expect_ok leaf "$app" "$lang" format --all
  expect_ok leaf "$app" "$lang" ci
  saved="$(passes_of "$repo")"
  [ -n "$saved" ] || die "$lang plain ci wrote no sentinel"
  bin="$repo/bin/_$lang"
  args_log="$WORK/step-args-$lang"
  : >"$args_log"
  for step in format lint test; do
    mv "$bin/$step" "$bin/$step.real"
    cat >"$bin/$step" <<EOF
#!/usr/bin/env bash
printf '%s:%s\n' "$step" "\$*" >>"$args_log"
exec bash -c '. "\$0.real"' "\$0" "\$@"
EOF
    chmod +x "$bin/$step"
  done
  formatted_edit "$app" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  for step in format lint test; do
    mv "$bin/$step.real" "$bin/$step"
  done
  grep -qxF "format:--check $src" "$args_log" || die "$lang ci --changed did not format only $src"
  grep -qxF "lint:$src" "$args_log" || die "$lang ci --changed did not lint only $src"
  grep -qxF "test:--settings $src" "$args_log" || die "$lang ci --changed did not test only $src"
  assert_eq "$(passes_of "$repo")" "$saved" "$lang ci --changed wrote a sentinel"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang plain ci skipped after ci --changed"
}

section_sentinels() {
  local repo app saved tests step
  fresh_app
  expect_fail leaf "$app" "$lang" ci
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang ci ran without its packages"
  expect_fail leaf "$app" "$lang" test
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang test ran without its packages"
  expect_ok leaf "$app" "$lang" dependencies
  cp "$app/package-lock.json" "$WORK/lock.keep"
  jq '.packages |= with_entries(if .key | startswith("node_modules/") then .value.version = "99.0.0" else . end)' \
    "$WORK/lock.keep" >"$app/package-lock.json"
  expect_fail leaf "$app" "$lang" test
  grep -q "node_modules does not match package-lock.json; run bin/dependencies" "${LAST_LOG}" ||
    die "$lang ran on packages its lockfile does not pin"
  mv "$WORK/lock.keep" "$app/package-lock.json"
  expect_fail leaf "$app" "$lang" ci
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci passed unformatted code"
  formatted "$app" "$lang" && die "$lang ci rewrote the source"
  expect_ok leaf "$app" "$lang" format --all
  formatted "$app" "$lang" || die "$lang format did not rewrite the source"
  expect_ok leaf "$app" "$lang" ci
  grep -q "bin/ci: \[1/4\] format" "${LAST_LOG}" || die "$lang did not print the format step"
  grep -q "bin/ci: \[4/4\] test" "${LAST_LOG}" || die "$lang did not print the test step"
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang first run did not write a sentinel"
  green_tally "$app" "$lang"
  saved="$(passes_of "$repo")"
  assert_eq "$(sed -E 's/-[0-9a-f]{64}$//' <<<"$saved" | sort -u | tr '\n' ' ')" "./build ./format ./lint ./test " \
    "the passes $lang saved, each named by its step and hash"
  npm_config_registry=http://127.0.0.1:1/ expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" && die "$lang second run rewrote the sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "$lang skip changed the hash"
  echo "sibling" >"$repo/NOTES.txt"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" && die "$lang sibling edit rewrote the sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "$lang sibling edit changed the hash"
  printf '\n' >>"$repo/bin/_$lang/build"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang kept its saved pass after its own script changed"
  tests="$(passes_of "$repo" | grep -F ./test-)"
  idle_test red 0 >"$app/tests/red.test.ts"
  expect_fail leaf "$app" "$lang" ci
  assert_eq "$(passes_of "$repo" | grep -F ./test-)" "$tests" "$lang saved a pass for the step that failed"
  expect_fail leaf "$app" "$lang" ci
  for step in "1/4] format" "2/4] lint" "3/4] build"; do
    grep -qF "[$step ✓ (unchanged since it passed)" "${LAST_LOG}" || die "$lang reran [$step on the tree it passed"
  done
  grep -qF "[4/4] test ✗" "${LAST_LOG}" || die "$lang did not rerun the step that failed"
  expect_fail leaf "$app" "$lang" ci --force
  grep -qF "(unchanged since it passed)" "${LAST_LOG}" && die "$lang --force skipped a step"
  rm "$app/tests/red.test.ts"
  cp "$repo/bin/_$lang/test" "$WORK/test.keep"
  awk '{ print } !done && /^\. .*\/lib\/start\.sh"$/ { print "chmod +x package.json"; done = 1 }' \
    "$WORK/test.keep" >"$repo/bin/_$lang/test"
  expect_ok leaf "$app" "$lang" ci --force
  grep -q "no sentinel: " "${LAST_LOG}" || die "$lang --force saved a pass for a file its own run changed"
  [ -x "$app/package.json" ] || die "$lang test step did not change package.json during the run"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang did not write once its files held still"
  cat "$WORK/test.keep" >"$repo/bin/_$lang/test"
  chmod -x "$app/package.json"
  [ -n "$(passes_of "$repo")" ] || die "$lang kept no saved pass"
}

section_changed() {
  local repo app
  committed_app
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" format --check "$(dirname "$(source_of "$lang")")"
  formatted "$app" "$lang" && die "$lang format --check rewrote a file in the folder it was given"
  expect_ok leaf "$app" "$lang" format
  formatted "$app" "$lang" || die "$lang format skipped an edited tracked file"
  unformat "$app" "$lang"
  expect_fail leaf_only format "$app" "$lang" ci --changed
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci --changed passed an unformatted file"
  formatted "$app" "$lang" && die "$lang ci --changed rewrote the edited file"
  expect_ok leaf "$app" "$lang" format --all
  : >"$WORK/listings"
  formatted_edit "$app" "$lang"
  PATH="$(listing_counter):$PATH" LISTING_LOG="$WORK/listings" expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(sort "$WORK/listings" | tr '\n' ' ')" "diff others " "the times $lang ci --changed listed the changed files"
  formatted_edit "$app" "$lang"
  unformat "$app" "$lang"
  git -C "$repo" commit -q -a -m "$lang unformatted"
  expect_fail leaf_only format "$app" "$lang" ci --force
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci passed a committed unformatted file"
  formatted "$app" "$lang" && die "$lang ci rewrote a committed file"
  idle_test red 0 >"$app/tests/red.test.ts"
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci did not report its format step failing"
  grep -q "step 'test' failed" "${LAST_LOG}" || die "$lang ci stopped at its first failing step"
}

section_changed_files() {
  local repo app
  committed_app
  changed_readers "$app" "$lang"
}

changed_readers() {
  local app="$1" lang="$2" lib script log="$WORK/changed-calls"
  lib="$(git -C "$app" rev-parse --show-toplevel)/bin/lib/deletions.sh"
  cp "$lib" "$lib.real"
  sed 's/^changed_files()/_changed_files_real()/' "$lib.real" >"$lib"
  cat >>"$lib" <<EOF

changed_files() {
  printf 'call\n' >>"$log"
  _changed_files_real "\$@"
}
EOF
  for script in format lint test; do
    : >"$log"
    run_log leaf "$app" "$lang" "$script"
    assert_eq "$(cat "$log")" "call" "the times $lang $script given no path read changed_files"
  done
  mv "$lib.real" "$lib"
}

listing_counter() {
  local dir="$WORK/listing-counter" real
  real="$(command -v git)"
  mkdir -p "$dir"
  cat >"$dir/git" <<EOF
#!/usr/bin/env bash
case " \$* " in
  *" diff "*) printf 'diff\n' >>"\$LISTING_LOG" ;;
  *" ls-files -z --others --exclude-standard -- . "*) printf 'others\n' >>"\$LISTING_LOG" ;;
esac
exec "$real" "\$@"
EOF
  chmod +x "$dir/git"
  printf '%s\n' "$dir"
}

language_sections typescript same_checks sentinels ci_plants node_warnings changed changed_files changed_ci named
