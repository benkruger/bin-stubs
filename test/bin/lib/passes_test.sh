#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

test_passes() {
  say "a sentinel is a file named by step and hash, in one store inside the repo's git folder"
  local repo report="$WORK/passes.report"
  repo="$(new_repo)"
  keep "$repo"
  cd "$repo" || return
  export PASSES_REPORT="$report"
  # shellcheck source=../../bin/lib/passes.sh
  . "$BIN_STUBS/bin/lib/passes.sh"
  assert_eq "$PASSES_DIR" "$(git rev-parse --path-format=absolute --git-common-dir)/ci-passes" "the store's folder"
  assert_eq "$(bash -c 'printf %s "${PASSES_REPORT-unset}"')" "unset" "the report file a step's own programs see"
  passes_held h1 format && die "a sentinel nothing saved was held"
  pass_save format h1
  pass_save lint h1
  assert_eq "$(passes_of "$repo")" "$(printf '%s\n' ./format-h1 ./lint-h1)" "the saved sentinels"
  passes_held h1 format lint build && die "a step with no sentinel was held beside two that have one"
  passes_held h2 format && die "a sentinel for another hash was held"
  passes_held h1 format lint || die "two saved sentinels were not held"
  assert_eq "$(cat "$report")" "$(printf '%s\n' "saved $PASSES_DIR/format-h1" "saved $PASSES_DIR/lint-h1" \
    "held $PASSES_DIR/format-h1" "held $PASSES_DIR/lint-h1")" "what a run reports it saved and held"
  pass_save build h2
  touch -t 202001010000 "$PASSES_DIR/format-h1" "$PASSES_DIR/lint-h1" "$PASSES_DIR/build-h2"
  passes_held h1 format lint || die "two old sentinels were not held"
  passes_prune
  assert_eq "$(passes_of "$repo")" "$(printf '%s\n' ./format-h1 ./lint-h1)" \
    "the sentinels a prune left: the old ones a run still holds"
  passes_clean
  assert_eq "$(passes_of "$repo")" "" "the sentinels a clean left"
  [ -d "$PASSES_DIR" ] || die "a clean removed the store's folder"
}

run_tests test_passes
