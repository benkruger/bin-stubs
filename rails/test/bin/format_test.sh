#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_root() {
  root_app
  root_steps app/models rb 'loose=1' 'loose = 1' $'class Wrong\nend'
}

section_format_plants() {
  local app
  committed_app
  pending_cops_off
  included_plant
  expect_fail leaf format app/models/included.rb
  said "Layout/EmptyLinesAfterModuleInclusion" "format let a pending cop stay off"
  expect_ok leaf format --fix app/models/included.rb
  [ -z "$(sed -n 5p "$app/app/models/included.rb")" ] || die "rails format left a pending cop's offense"
  printf 'inherit_from: missing.yml\n' >"$app/.rubocop.yml"
  expect_fail leaf format app/models/add.rb
  said "missing.yml" "format passed a RuboCop that could not run"
}

run_sections root format_plants
