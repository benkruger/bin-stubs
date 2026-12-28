#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load build_plants knobs language seeds

plain_leaf() {
  local app="$1" lang="$2" script="$3"
  shift 3
  (cd "$app" && untuned APP_DIR="$app" "$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/$script" "$@")
}

test_typescript_build_tools() {
  say "typescript bin/build takes tools at once from its knob"
  local lang=typescript app tools
  committed_app
  tools="$app/node_modules/.bin"
  mv "$tools/tsc" "$tools/tsc.real"
  counting_tool "$tools/tsc"
  printf 'exec "%s" "$@"\n' "$tools/tsc.real" >>"$tools/tsc"
  export RUNNING="$WORK/tools-running"
  mkdir "$RUNNING"
  BIN_KNOB_TOOLS=1 expect_ok leaf "$app" "$lang" build
  assert_eq "$(most_at_once)" 1 "the most tools typescript bin/build ran at once with the knob at 1"
  assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 2 "the tools typescript bin/build ran with the knob at 1"
  rm "$RUNNING.counts"
  expect_ok plain_leaf "$app" "$lang" build
  assert_eq "$(most_at_once)" 2 "the most tools typescript bin/build ran at once with no knob set"
  unset RUNNING
}

section_whole() {
  local app
  committed_app
  whole_app "$app" "$lang"
}

whole_app() {
  local app="$1" lang="$2" lint_plant lint_body lint_find source_plant source_body
  lint_plant_of "$lang"
  mkdir -p "$app/$(dirname "$lint_plant")"
  printf '%s\n' "$lint_body" >"$app/$lint_plant"
  [ "$lang" != shell ] || chmod +x "$app/$lint_plant"
  git -C "$app" add -- "$lint_plant"
  git -C "$app" commit -q -m "lint plant"
  expect_fail leaf_only lint "$app" "$lang" ci --force
  grep -qF "$lint_find" "${LAST_LOG}" || die "$lang ci did not lint a committed file"
  git -C "$app" rm -qf -- "$lint_plant"
  git -C "$app" commit -q -m "lint plant gone"
  [ -n "${source_plant:-}" ] || return 0
  printf '%s\n' "$source_body" >"$app/$source_plant"
  git -C "$app" add -- "$source_plant"
  git -C "$app" commit -q -m "source plant"
  expect_fail leaf_only test "$app" "$lang" ci --force
  grep -qF "no mirrored test for $source_plant" "${LAST_LOG}" || die "$lang ci did not test a committed source"
  git -C "$app" rm -qf -- "$source_plant"
  git -C "$app" commit -q -m "source plant gone"
}

language_sections typescript whole build_plants
run_tests test_typescript_build_tools
