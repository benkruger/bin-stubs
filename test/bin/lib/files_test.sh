#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load gate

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

run_tests test_files
