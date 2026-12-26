#!/usr/bin/env bash

section_smoke() {
  local repo app saved step
  committed_app
  expect_ok leaf "$app" "$lang" ci
  green_tally "$app" "$lang"
  saved="$(passes_of "$repo")"
  expect_ok leaf "$app" "$lang" ci
  ! grep -q "sentinel written" "${LAST_LOG}" || die "$lang ci did not skip a tree it passed"
  formatted_edit "$app" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(passes_of "$repo")" "$saved" "the passes $lang ci --changed left"
  untested_source "$app" "$lang"
  broken_source "$app" "$lang"
  red_file "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci
  for step in format lint build test; do
    grep -q "step '$step' failed" "${LAST_LOG}" || die "$lang ci passed its $step step on a source that does not parse"
  done
}

untested_source() {
  local app="$1" lang="$2" step source_plant source_body
  lint_plant_of "$lang"
  [ -n "$source_plant" ] || return 0
  printf '%s\n' "$source_body" >"$app/$source_plant"
  for step in "ci --changed" "test --all"; do
    expect_fail leaf "$app" "$lang" "${step% *}" "${step#* }"
    grep -qF "bin/${step% *}: no mirrored test for $source_plant → " "${LAST_LOG}" ||
      die "$lang $step passed a source with no test"
  done
  rm "$app/$source_plant"
}

broken_source() {
  local file
  file="$1/$(source_of "$2")"
  if [ "$2" = svelte ]; then
    printf '{#if}\n' >>"$file"
  else
    printf '(\n' >>"$file"
  fi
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
