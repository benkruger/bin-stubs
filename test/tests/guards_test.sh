#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load copy_list guards

# shellcheck source=guards_test/lib/planted.sh
. "${BASH_SOURCE[0]%/*}/guards_test/lib/planted.sh"
# shellcheck source=guards_test/lib/forms.sh
. "${BASH_SOURCE[0]%/*}/guards_test/lib/forms.sh"
# shellcheck source=guards_test/lib/rules.sh
. "${BASH_SOURCE[0]%/*}/guards_test/lib/rules.sh"
# shellcheck source=guards_test/lib/skips.sh
. "${BASH_SOURCE[0]%/*}/guards_test/lib/skips.sh"
# shellcheck source=guards_test/lib/configs.sh
. "${BASH_SOURCE[0]%/*}/guards_test/lib/configs.sh"
# shellcheck source=guards_test/lib/perl.sh
. "${BASH_SOURCE[0]%/*}/guards_test/lib/perl.sh"

test_guards_copy_list() {
  say "guards fail a file from bin-stubs that changed, is missing or lost its executable bit"
  local repo again="prime this repo again" stray="not in tests/copy-list; bin/_<language>/ holds only bin-stubs's files"
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^(tests/(guards$|lib/)|bin/lib/(tmp|cpus|newest)\.sh$|bin/ci$|bin/_shell/(ci|lint)$)'
  assert_eq "$(copy_list_guard "$repo")" "" "a repo holding bin-stubs's files as shipped"

  cp "$repo/.gitignore" "$WORK/ignore.keep"
  printf 'lib/\n' >>"$repo/.gitignore"
  copy_list_guard "$repo" >/dev/null
  grep -qxF "guards: bin/lib/cpus.sh: git ignores it, so a clone would lack it; narrow the .gitignore line that covers it" "${LAST_LOG}" ||
    die "guards passed a file of bin-stubs's that git ignores"
  mv "$WORK/ignore.keep" "$repo/.gitignore"

  printf 'echo changed\n' >>"$repo/bin/ci"
  rm "$repo/bin/_shell/lint"
  chmod -x "$repo/bin/_shell/ci"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/bin/_shell/extra"
  assert_eq "$(copy_list_guard "$repo")" "$(printf 'guards: %s\n' \
    "bin/_shell/ci: not executable; $again" \
    "bin/_shell/lint: missing; $again" \
    "bin/ci: differs from the copy bin-stubs shipped; $again" \
    "bin/_shell/extra: $stray")" "planted copies"

  rm "$repo/tests/copy-list"
  assert_eq "$(copy_list_guard "$repo")" "guards: tests/copy-list: missing; $again" "a repo with no list"
  cp "$BIN_STUBS/bin/copy-list" "$repo/bin/copy-list"
  assert_eq "$(copy_list_guard "$repo")" "" "a repo that holds bin/copy-list, as bin-stubs does"
}

over_cap() {
  run_log "$1/tests/guards"
  sed -n 's/^guards: \(.*\): 70000 bytes, over the 65536-byte cap$/\1/p' "${LAST_LOG}" | tr '\n' ' '
}

test_generated_files() {
  say "guards hold a big file to the size cap unless the root .gitattributes marks it generated"
  local repo
  repo="$(bare_guards)"
  keep "$repo"
  mkdir -p "$repo/data" "$repo/web"
  head -c 70000 /dev/zero | tr '\0' 'a' >"$repo/data/structure.sql"
  cp "$repo/data/structure.sql" "$repo/web/schema.sql"
  assert_eq "$(over_cap "$repo")" "data/structure.sql web/schema.sql " "big files nothing marks"
  printf 'data/structure.sql linguist-generated\n' >>"$repo/.gitattributes"
  assert_eq "$(over_cap "$repo")" "web/schema.sql " "a big file beside one the root .gitattributes marks generated"
  printf 'schema.sql linguist-generated\n' >"$repo/web/.gitattributes"
  assert_eq "$(over_cap "$repo")" "web/schema.sql " "a big file only its own folder's .gitattributes marks generated"
}

test_guards_leave_eslint() {
  say "guards leave a TypeScript app's comments to its ESLint run and read every other script's"
  local repo
  repo="$(new_repo)"
  keep "$repo"
  prime_repo "$repo" typescript javascript
  mkdir -p "$repo/web/src" "$repo/tool/src"
  printf '{ "name": "web" }\n' | tee "$repo/web/package.json" >"$repo/tool/package.json"
  printf '{}\n' >"$repo/web/tsconfig.json"
  printf '// a note\nexport const one = 1;\n' | tee "$repo/web/src/a.ts" >"$repo/tool/src/a.js"
  expect_fail "$repo/tests/guards"
  grep -q "tool/src/a.js:1: a comment" "${LAST_LOG}" || die "the guards passed a comment in a JavaScript app"
  ! grep -q "web/src/a.ts:1: a comment" "${LAST_LOG}" || die "the guards read a file the app's own lint reads"
}

run_tests test_bare_guards test_guards_scans test_guards_pins test_guards_tools test_guards_leave_eslint test_guards_markdownlint test_guard_gaps test_backward_wording test_shellcheck_cache test_guards_copy_list test_generated_files test_rule_citations test_claude_rule_names test_vendored_files test_ignored_output test_swift_limits test_clean_names test_comment_kinds test_middleware_code test_vite_test_keys test_bodyless_tests test_mocha_marks test_time_limit_flags test_comment_forms test_silencer_forms test_js_call_forms test_sourced_names test_planted_repo
