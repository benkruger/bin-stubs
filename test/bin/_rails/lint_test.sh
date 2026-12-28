#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load inputs knobs lint_plants

test_rails_lint_tools() {
  say "rails bin/lint takes tools at once from its knob"
  local repo app stubs="$WORK/tool-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/rails" "$stubs"
  printf 'rails\n' >"$repo/rails/app.txt"
  app="$(cd "$repo/rails" && pwd)"
  counting_tool "$stubs/bundle"
  export RUNNING="$WORK/tools-running"
  mkdir "$RUNNING"
  expect_ok env PATH="$stubs:$PATH" BIN_KNOB_TOOLS=1 APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_rails/lint" --all
  assert_eq "$(most_at_once)" 1 "the most tools rails bin/lint ran at once with the knob at 1"
  assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 2 "the tools rails bin/lint ran with the knob at 1"
  rm "$RUNNING.counts"
  expect_ok untuned PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_rails/lint" --all
  assert_eq "$(most_at_once)" 2 "the most tools rails bin/lint ran at once with no knob set"
  unset RUNNING
}

language_sections rails lint_plants named refusals
run_tests test_rails_lint_tools
