#!/usr/bin/env bash

load changed_ci language node_helpers node_sources seeds

both_catch() {
  local what="$1" run said check=(leaf)
  [ "$2" = all ] || check=(leaf_only "$2")
  shift 2
  for run in --changed --force; do
    expect_fail "${check[@]}" "$app" "$lang" ci "$run"
    for said in "$@"; do
      grep -qE -- "$said" "${LAST_LOG}" || die "$lang ci $run did not name $what"
    done
  done
}

put_back() {
  git -C "$repo" reset -q --hard
  git -C "$repo" clean -q -f -d
}

save_all() {
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "$1"
}

wrong_sum() {
  local file
  file="$app/$(source_of "$lang")"
  sed -e 's/a + b/a - b/' -e 's/left + right/left - right/' "$file" >"$file.raw"
  cat "$file.raw" >"$file"
  rm "$file.raw"
}

broken_source() {
  local file
  file="$app/$(source_of "$lang")"
  if [ "$lang" = svelte ]; then
    printf '{#if}\n' >>"$file"
  else
    printf '(\n' >>"$file"
  fi
}

section_same_checks() {
  local lang="$1" repo app source_plant source_body
  committed_app
  wrong_sum
  both_catch "a failing test" test "step 'test' failed"
  put_back
  broken_source
  both_catch "a source that does not parse" all "step 'format' failed" "step 'lint' failed" "step 'build' failed"
  put_back
  lint_plant_of "$lang"
  if [ -n "$source_plant" ]; then
    printf '%s\n' "$source_body" >"$app/$source_plant"
    both_catch "a source with no test" test "bin/test: no mirrored test for $source_plant → "
    put_back
    rm "$app/$(source_of "$lang")"
    both_catch "a test whose source is gone" test "no source for test|step 'test' failed"
    put_back
  fi
  case "$lang" in
    shell)
      printf 'false\n' >>"$app/test/run"
      save_all "a test/run that fails"
      formatted_edit "$app" "$lang"
      both_catch "what only test/run sees" test "step 'test' failed"
      ;;
    typescript | svelte)
      left_out_test
      left_out_spec
      ;;
    javascript) left_out_spec ;;
  esac
}

left_out_test() {
  local ext=ts from=../src/double config="$app/vitest.config.ts"
  if [ "$lang" = svelte ]; then
    ext=js from=../src/double.js config="$app/vitest.config.js"
  fi
  doubling "$app/src/double.$ext"
  doubling_twin "$app/tests/double.test.$ext" "$from" "$lang"
  save_all "a second source"
  if [ "$lang" = svelte ]; then
    sed 's/environment: "jsdom"/&, exclude: ["node_modules\/**", "tests\/double.test.js"]/' "$config" >"$config.raw"
    mv "$config.raw" "$config"
  else
    printf 'export default { test: { exclude: ["node_modules/**", "tests/double.test.ts"] } };\n' >"$config"
  fi
  both_catch "a test a setting leaves out" test "Vitest never runs tests/double\.test\.$ext; remove the setting that leaves it out"
  put_back
}

left_out_spec() {
  playwright_stub "$app"
  printf 'export {};\n' | tee "$app/e2e/home.spec.js" >"$app/e2e/old.spec.js"
  printf 'export default { testDir: "./e2e" };\n' >"$app/playwright.config.js"
  playwright_lists "$app" all 30000 0 home.spec.js:1 old.spec.js:1
  save_all "two browser tests"
  printf 'export default { testDir: "./e2e", testIgnore: "old.spec.js" };\n' >"$app/playwright.config.js"
  playwright_lists "$app" own 30000 0 home.spec.js:1
  both_catch "a browser test a setting leaves out" test "Playwright never runs e2e/old\.spec\.js:1; remove the setting that leaves it out"
}
