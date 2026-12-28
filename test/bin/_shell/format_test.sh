#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language seeds

lang_format() {
  local lang="$1" app
  say "$lang bin/format rewrites only what --check reports"
  committed_app
  unformat "$app" "$lang"
  expect_fail leaf "$app" "$lang" format --check "$(source_of "$lang")"
  formatted "$app" "$lang" && die "$lang format --check rewrote the source"
  expect_ok leaf "$app" "$lang" format "$(source_of "$lang")"
  formatted "$app" "$lang" || die "$lang format did not rewrite the source"
  expect_ok leaf "$app" "$lang" format --check --all
}

test_shell_format() { lang_format shell; }

run_tests test_shell_format
