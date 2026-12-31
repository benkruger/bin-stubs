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
  expect_ok leaf "$app" "$lang" format --fix
  expect_ok leaf "$app" "$lang" ci
  saved="$(passes_of "$repo")"
  bin="$app/bin"
  args_log="$WORK/step-args-$lang"
  : >"$args_log"
  for step in format lint test; do
    cp "$bin/$step" "$WORK/$step.keep"
    {
      printf '%s\n' '#!/usr/bin/env bash' "printf '%s:%s\\n' $step \"\$*\" >>\"$args_log\""
      cat "$WORK/$step.keep"
    } >"$bin/$step"
  done
  git -C "$repo" commit -q -am "log each step"
  formatted_edit "$app" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  for step in format lint test; do
    cp "$WORK/$step.keep" "$bin/$step"
  done
  assert_eq "$(LC_ALL=C sort "$args_log")" "$(printf '%s\n' "format:--changed $src" "lint:--changed $src" "test:--changed $src")" \
    "what $lang ci --changed gave each step"
  assert_eq "$(passes_of "$repo")" "$saved" "the passes after $lang ci --changed"
  expect_ok leaf "$app" "$lang" ci
  grep -q "gate green" "${LAST_LOG}" || die "$lang plain ci skipped after ci --changed"
}

section_sentinels() {
  local repo app saved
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
  unformat "$app" "$lang"
  expect_ok leaf "$app" "$lang" format --fix
  formatted "$app" "$lang" || die "$lang format --fix did not rewrite the source"
  expect_ok leaf "$app" "$lang" ci
  green_tally "$app" "$lang"
  saved="$(passes_of "$repo")"
  npm_config_registry=http://127.0.0.1:1/ expect_ok leaf "$app" "$lang" ci
  [ ! -s "${LAST_LOG}" ] || die "$lang ci ran again with nothing changed"
  echo "sibling" >"$repo/NOTES.txt"
  expect_ok leaf "$app" "$lang" ci
  [ ! -s "${LAST_LOG}" ] || die "$lang ci ran again after an edit outside its folder"
  printf '\n' >>"$app/bin/build"
  expect_ok leaf "$app" "$lang" ci
  grep -q "gate green" "${LAST_LOG}" || die "$lang kept its saved pass after its own script changed"
  saved="$(passes_of "$repo")"
  idle_test red 0 >"$app/tests/red.test.ts"
  expect_fail leaf "$app" "$lang" ci
  grep -qF "[4/4] test ✗" "${LAST_LOG}" || die "$lang passed a failing test"
  assert_eq "$(passes_of "$repo")" "$saved" "the passes after a failing $lang ci"
}

section_changed() {
  local repo app
  committed_app
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" format "$(dirname "$(source_of "$lang")")"
  formatted "$app" "$lang" && die "$lang format rewrote a file in the folder it was given"
  expect_ok leaf "$app" "$lang" format --fix
  : >"$WORK/listings"
  formatted_edit "$app" "$lang"
  PATH="$(listing_counter):$PATH" LISTING_LOG="$WORK/listings" expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(sort "$WORK/listings" | tr '\n' ' ')" "diff others " "the times $lang ci --changed listed the changed files"
  unformat "$app" "$lang"
  git -C "$repo" commit -q -a -m "$lang unformatted"
  idle_test red 0 >"$app/tests/red.test.ts"
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci passed a committed unformatted file"
  grep -q "step 'test' failed" "${LAST_LOG}" || die "$lang ci stopped at its first failing step"
  formatted "$app" "$lang" && die "$lang ci rewrote a committed file"
  return 0
}

section_node_deletions() {
  local repo app
  committed_app
  rm "$app/README.md"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed skipped its steps when only a deletion changed"
  git -C "$app" checkout -q -- README.md
  doubling "$app/src/my page.ts"
  doubling_twin "$app/tests/my page.test.ts" "../src/my page" "$lang"
  git -C "$app" add -A .
  git -C "$app" commit -q -m "a source with a space in its name"
  git -C "$app" mv "src/my page.ts" "src/our page.ts"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -qF "bin/test: no source for test tests/my page.test.ts" "${LAST_LOG}" || die "$lang ci --changed passed a test its renamed source left behind"
  git -C "$app" mv "tests/my page.test.ts" "tests/our page.test.ts"
  doubling_twin "$app/tests/our page.test.ts" "../src/our page" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed ran no test after a rename"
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

language_sections typescript same_checks sentinels ci_plants node_warnings changed changed_ci named node_deletions
