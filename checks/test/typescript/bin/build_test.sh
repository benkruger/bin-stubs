#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load build_plants language seeds

section_whole() {
  local app
  committed_app
  whole_app "$app" "$lang"
}

whole_app() {
  local app="$1" lang="$2" lint_plant lint_body lint_find source_plant source_body
  lint_plant_of "$lang"
  printf '%s\n' "$lint_body" >"$app/$lint_plant"
  git -C "$app" add -- "$lint_plant"
  git -C "$app" commit -q -m "lint plant"
  expect_fail leaf_only lint "$app" "$lang" ci --force
  grep -qF "$lint_find" "${LAST_LOG}" || die "$lang ci did not lint a committed file"
  git -C "$app" rm -qf -- "$lint_plant"
  git -C "$app" commit -q -m "lint plant gone"
  printf '%s\n' "$source_body" >"$app/$source_plant"
  git -C "$app" add -- "$source_plant"
  git -C "$app" commit -q -m "source plant"
  expect_fail leaf_only test "$app" "$lang" ci --force
  grep -qF "no mirrored test for $source_plant" "${LAST_LOG}" || die "$lang ci did not test a committed source"
  git -C "$app" rm -qf -- "$source_plant"
  git -C "$app" commit -q -m "source plant gone"
}

language_sections typescript whole build_plants
