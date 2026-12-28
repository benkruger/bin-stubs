#!/usr/bin/env bash

load changed_ci language plants seeds

section_smoke() {
  local lang="$1" repo app saved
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
