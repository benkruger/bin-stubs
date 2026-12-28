#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language language_cases twins

test_sources_javascript() {
  say "JavaScript pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_javascript/lib/sources.sh" "src/a/b.js tests/a/b.test.js" "src/c.mjs tests/c.test.mjs" \
    "lib/d.js lib/test-d.js"
}

test_root_js() {
  say "a root JavaScript app's build leaves its sibling apps out"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  node --version | sed 's/^v//' >"$repo/.nvmrc"
  printf '{ "name": "root", "private": true, "type": "module" }\n' >"$repo/package.json"
  (cd "$repo" && npm pkg set "packageManager=npm@$(npm --version)")
  stub_npm_install "$repo"
  mkdir -p "$repo/src" "$repo/web"
  printf 'export const ok = 1;\n' >"$repo/src/ok.js"
  printf '{ "name": "web", "private": true }\n' >"$repo/web/package.json"
  printf 'export const broken = (;\n' >"$repo/web/broken.js"
  expect_ok "$repo/bin/_javascript/build" --all
  printf 'export const broken = (;\n' >"$repo/src/broken.js"
  expect_fail "$repo/bin/_javascript/build" --all
  grep -q "src/broken.js:1" "${LAST_LOG}" || die "the root app's build skipped its own file"
  grep -q "web/broken.js" "${LAST_LOG}" && die "the root app's build checked a sibling app's file"
  return 0
}

test_file_kinds_javascript() {
  say "JavaScript tells a test from a source by its name, in every common form"
  assert_eq "$(kinds_of "$WORK/kinds" "$BIN_STUBS/bin/_javascript/lib/sources.sh" test-a.js lib/test-a.js tests/a_test.js src/a.js)" \
    $'test-a.js test\nlib/test-a.js test\ntests/a_test.js test\nsrc/a.js source' "JavaScript's kinds"
}

language_sections javascript source_rules
run_tests test_sources_javascript test_file_kinds_javascript test_root_js
