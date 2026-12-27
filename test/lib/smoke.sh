#!/usr/bin/env bash

section_smoke() {
  local repo app saved
  committed_app
  expect_ok leaf "$app" "$lang" ci
  green_tally "$app" "$lang"
  saved="$(passes_of "$repo")"
  expect_ok leaf "$app" "$lang" ci
  ! grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci did not skip a tree it passed"
  formatted_edit "$app" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(passes_of "$repo")" "$saved" "the passes $lang ci --changed left"
}

section_biome() {
  local repo app
  fresh_app
  old_biome "$app/biome.json"
  expect_ok leaf "$app" "$lang" dependencies
  biome_migrations "$app"
  expect_ok leaf "$app" "$lang" test
}

shared_findings() {
  local bin="$1" lang script
  while read -r lang script; do
    cmp -s "$bin/_typescript/$script" "$bin/_$lang/$script" ||
      echo "$lang $script is not the TypeScript one, whose tests stand for both"
  done <<'LIST'
svelte ci
svelte format
svelte lint
svelte dependencies
svelte open
svelte qa
svelte lib/toolchain.sh
javascript open
javascript qa
javascript lib/toolchain.sh
LIST
}

test_shared_scripts() {
  say "a script tested only in TypeScript is the same file in every language that shares it"
  local plant="$WORK/bin"
  assert_eq "$(shared_findings "$BIN_STUBS/bin")" "" "the shared scripts"
  copy_dir "$BIN_STUBS/bin" "$plant"
  printf '\n' >>"$plant/_svelte/lint"
  assert_eq "$(shared_findings "$plant")" "svelte lint is not the TypeScript one, whose tests stand for both" \
    "a planted difference"
}
