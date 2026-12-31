#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load language seeds

test_shell_format() {
  say "shell bin/format reports an unformatted script, and rewrites it only with --fix"
  local lang=shell app
  committed_app
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" format "$(source_of "$lang")"
  formatted "$app" "$lang" && die "$lang format rewrote the source without --fix"
  expect_ok leaf "$app" "$lang" format --fix "$(source_of "$lang")"
  formatted "$app" "$lang" || die "$lang format --fix did not rewrite the source"
  expect_ok leaf "$app" "$lang" format
}

run_tests test_shell_format
