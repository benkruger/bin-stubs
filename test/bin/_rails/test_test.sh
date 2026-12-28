#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language language_cases seeds test_plants

section_spaced() {
  local repo app
  ensure_template
  mkdir -p "$WORK/with space"
  repo="$WORK/with space/${TEMPLATE##*/}"
  clone_dir "$TEMPLATE" "$repo"
  keep "$repo"
  app="$repo/$lang"
  expect_ok leaf "$app" "$lang" test --all
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang test failed in a folder with a space"
}

language_sections rails testbar spaced test_plants strays
