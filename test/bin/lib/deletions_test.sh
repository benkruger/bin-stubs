#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language node_sources seeds

test_changed_ci_timeout() {
  say "bin/ci --changed never counts an app's .ci-timeout as a change"
  local repo lang
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/sh/test"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'echo shell-suite-ran' >"$repo/sh/test/run"
  chmod +x "$repo/sh/test/run"
  printf 'host 1 5\n' >"$repo/sh/.ci-timeout"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "shell app"
  printf 'host 1 6\n' >"$repo/sh/.ci-timeout"
  for lang in typescript svelte javascript python rails rust ios shell; do
    run_log env APP_DIR="$repo/sh" "$repo/bin/_$lang/ci" --changed --files
    assert_rc 0 "$lang ci --changed --files with only a .ci-timeout edited"
    [ ! -s "${LAST_LOG}" ] || die "$lang ci --changed --files listed a .ci-timeout"
  done
  expect_ok "$repo/bin/ci" --changed --sh
  grep -q shell-suite-ran "${LAST_LOG}" && die "bin/ci --changed --sh ran the suite for an edited .ci-timeout"
  rm "$repo/sh/.ci-timeout"
  expect_ok "$repo/bin/ci" --changed --sh
  grep -q shell-suite-ran "${LAST_LOG}" && die "bin/ci --changed --sh ran the suite for a deleted .ci-timeout"
  return 0
}

test_changed_files_helper() {
  say "changed_files lists existing changed and new files, skips excluded folders and nested apps, and deleted_twin_findings uses bin/ci"
  local repo out
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/sub" "$repo/node_modules/pkg" "$repo/web/src" "$repo/vendor"
  printf 'a\n' >"$repo/keep.txt"
  printf 'b\n' >"$repo/drop.txt"
  printf '{}\n' >"$repo/web/package.json"
  printf '{}\n' >"$repo/web/tsconfig.json"
  printf 'gone\n' >"$repo/web/src/gone.ts"
  printf 'v\n' >"$repo/vendor/tool.js"
  git -C "$repo" add -A
  git -C "$repo" add -f vendor
  git -C "$repo" commit -q -m "init"
  printf 'edited\n' >"$repo/keep.txt"
  printf 'edited\n' >"$repo/vendor/tool.js"
  rm "$repo/drop.txt" "$repo/web/src/gone.ts"
  printf 'new\n' >"$repo/added.txt"
  printf 'pkg\n' >"$repo/node_modules/pkg/index.js"
  printf 'nested\n' >"$repo/web/src/a.ts"
  out="$(
    cd "$repo" || exit 1
    # shellcheck source=../../bin/lib/deletions.sh
    . "$BIN_STUBS/bin/lib/deletions.sh"
    changed_files vendor
    echo deleted:
    deleted_paths
  )"
  assert_eq "$out" "$(printf '%s\n' added.txt keep.txt deleted: drop.txt)" "changed_files and deleted_paths filtering"
  mkdir -p "$repo/src" "$repo/tests"
  printf 'x\n' >"$repo/src/a.ts"
  printf 't\n' >"$repo/tests/a.test.ts"
  git -C "$repo" add src tests
  git -C "$repo" commit -q -m "pair"
  rm "$repo/src/a.ts"
  out="$(
    cd "$repo" || exit 1
    # shellcheck source=../../bin/_typescript/lib/sources.sh
    . "$BIN_STUBS/bin/_typescript/lib/sources.sh"
    # shellcheck source=../../bin/lib/deletions.sh
    . "$BIN_STUBS/bin/lib/deletions.sh"
    deleted_twin_findings
  )"
  assert_eq "$out" "bin/ci: no source for test tests/a.test.ts" "deleted_twin_findings prefix for deleted source"
  git -C "$repo" checkout -q -- src/a.ts
  rm "$repo/tests/a.test.ts"
  out="$(
    cd "$repo" || exit 1
    # shellcheck source=../../bin/_typescript/lib/sources.sh
    . "$BIN_STUBS/bin/_typescript/lib/sources.sh"
    # shellcheck source=../../bin/lib/twins.sh
    . "$BIN_STUBS/bin/lib/twins.sh"
    deleted_twin_findings
  )"
  assert_eq "$out" "bin/ci: no mirrored test for src/a.ts → tests/a.test.ts" "deleted_twin_findings prefix for deleted twin"
}

section_node_deletions() {
  local lang="$1" app ext=js ending=.js
  committed_app
  if [ "$lang" = typescript ]; then
    ext=ts ending=""
  fi
  rm "$app/README.md"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed skipped its steps when only a deletion changed"
  git -C "$app" checkout -q -- README.md
  expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(cat "${LAST_LOG}")" "" "what $lang ci --changed prints with nothing changed"
  node_renames "$app" "$lang" "$ext" "$ending"
}

node_renames() {
  local app="$1" lang="$2" ext="$3" ending="$4"
  doubling "$app/src/my page.$ext"
  doubling_twin "$app/tests/my page.test.$ext" "../src/my page$ending" "$lang"
  git -C "$app" add -A .
  git -C "$app" commit -q -m "a source with a space in its name"
  git -C "$app" mv "src/my page.$ext" "src/our page.$ext"
  git -C "$app" mv "tests/my page.test.$ext" "tests/our page.test.$ext"
  doubling_twin "$app/tests/our page.test.$ext" "../src/our page$ending" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed ran no test after a rename"
  git -C "$app" reset -q --hard HEAD
  git -C "$app" mv "src/my page.$ext" "src/our page.$ext"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -qxF "bin/ci: no source for test tests/my page.test.$ext" "${LAST_LOG}" || die "$lang ci --changed passed a test its renamed source left behind"
  git -C "$app" reset -q --hard HEAD
  rm "$app/tests/my page.test.$ext"
  expect_fail leaf "$app" "$lang" ci --changed
  grep -qxF "bin/ci: no mirrored test for src/my page.$ext → tests/my page.test.$ext" "${LAST_LOG}" ||
    die "$lang ci --changed passed a source whose test was deleted"
  rm "$app/src/my page.$ext"
  expect_ok leaf_only test "$app" "$lang" ci --changed
  grep -qF "[4/4] test ✓" "${LAST_LOG}" || die "$lang ci --changed ran no test after a source and its test were deleted"
  git -C "$app" reset -q --hard HEAD~1
}

language_sections typescript node_deletions
run_tests test_changed_ci_timeout test_changed_files_helper
