#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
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
  local repo again="prime this repo again"
  repo="$(new_repo)"
  keep "$repo"
  copy_listed "$repo" '^(checks/bin/(guards$|lib/)|bin/ci$|shell/bin/(ci$|lint$|lib/app\.sh$))'
  assert_eq "$(copy_list_guard "$repo")" "" "a repo holding bin-stubs's files as shipped"

  cp "$repo/.gitignore" "$WORK/ignore.keep"
  printf 'lib/\n' >>"$repo/.gitignore"
  copy_list_guard "$repo" >/dev/null
  grep -qxF "guards: shell/bin/lib/app.sh: git ignores it, so a clone would lack it; narrow the .gitignore line that covers it" "${LAST_LOG}" ||
    die "guards passed a file of bin-stubs's that git ignores"
  mv "$WORK/ignore.keep" "$repo/.gitignore"

  printf 'echo changed\n' >>"$repo/bin/ci"
  rm "$repo/shell/bin/lint"
  chmod -x "$repo/shell/bin/ci"
  assert_eq "$(copy_list_guard "$repo")" "$(printf 'guards: %s\n' \
    "bin/ci: differs from the copy bin-stubs shipped; $again" \
    "shell/bin/ci: not executable; $again" \
    "shell/bin/lint: missing; $again")" "planted copies"

  rm "$repo/checks/copy-list"
  assert_eq "$(copy_list_guard "$repo")" "guards: checks/copy-list: missing; $again" "a repo with no list"
  cp "$BIN_STUBS/bin/copy-list" "$repo/bin/copy-list"
  assert_eq "$(copy_list_guard "$repo")" "" "a repo that holds bin/copy-list, as bin-stubs does"
}

filler() { head -c "$1" /dev/zero | tr '\0' 'a'; }

repeated() {
  local n
  for n in $(seq "$1"); do echo "$2"; done
}

test_caps() {
  say "guards fail a file, a rule or a CLAUDE.md just over its cap"
  local repo rules finding line
  forms_repo
  rules="$repo/.claude/rules"
  mkdir -p "$rules"
  line="$(filler 79)"
  filler 65537 >"$repo/big.txt"
  printf '# Long\n\n%s\n' "$(repeated 19 a)" >"$rules/long.md"
  printf '# Wide\n\n%s\n' "$(filler 2000)" >"$rules/wide.md"
  printf '# Line\n\n%s\n' "$(filler 81)" >"$rules/line.md"
  for finding in 1 2 3 4 5 6 7 8 9; do
    printf '# Filler\n\n%s\n' "$(repeated 18 "$line")" >"$rules/filler$finding.md"
  done
  printf '# Project\n\n%s\n' "$(repeated 399 'Each line here is thirty-one ch')" >"$repo/CLAUDE.md"
  expect_fail "$repo/checks/bin/guards"
  for finding in "big.txt: 65537 bytes, over the 65536-byte cap" ".claude/rules/long.md: 21 lines (cap 20)" \
    ".claude/rules/wide.md: 2009 characters (cap 2000)" ".claude/rules/line.md:3: 81 characters (cap 80)" \
    ".claude/rules: 15195 characters in rules loaded at launch (cap 12000)" \
    "CLAUDE.md: 401 lines (cap 400)" "CLAUDE.md: 12779 characters (cap 12000)"; do
    grep -qF "guards: $finding" "${LAST_LOG}" || die "the guards passed $finding"
  done
}

over_cap() {
  run_log "$1/checks/bin/guards"
  sed -n 's/^guards: \(.*\): 70000 bytes, over the 65536-byte cap$/\1/p' "${LAST_LOG}" | tr '\n' ' '
}

test_generated_files() {
  say "guards hold a big file to the size cap unless the root .gitattributes marks it generated"
  local repo
  forms_repo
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
  mkdir -p "$repo/src" "$repo/web/src" "$repo/tool/src"
  add_app "$repo" typescript
  add_app "$repo/web" typescript
  add_app "$repo/tool" javascript
  printf '// a note\nexport const one = 1;\n' | tee "$repo/src/a.ts" "$repo/web/src/a.ts" >"$repo/tool/src/a.js"
  expect_fail "$repo/checks/bin/guards"
  grep -q "tool/src/a.js:1: a comment" "${LAST_LOG}" || die "the guards passed a comment in a JavaScript app"
  ! grep -q "src/a.ts:1: a comment" "${LAST_LOG}" || die "the guards read a file the app's own lint reads"
}

run_tests test_bare_guards test_guards_pins test_guards_tools test_guards_leave_eslint test_guard_gaps test_backward_wording test_guards_copy_list test_caps test_generated_files test_rule_citations test_claude_rule_names test_vendored_files test_ignored_output test_swift_limits test_clean_names test_comment_kinds test_middleware_code test_vite_test_keys test_bodyless_tests test_mocha_marks test_time_limit_flags test_comment_forms test_silencer_forms test_js_call_forms test_planted_repo
