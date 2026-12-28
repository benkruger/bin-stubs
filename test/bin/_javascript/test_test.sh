#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language language_cases plants seeds test_plants

section_answers() {
  local lang="$1" app
  committed_app
  audit_on_skip "$app" "$lang"
  expect_ok leaf "$app" "$lang" build
  printf '1.0.0\n' >"$app/.nvmrc"
  CI="" expect_fail leaf "$app" "$lang" ci
  grep -qE "gate RED \(main\) — the toolchain does not match its pin \(above\)\.$" "${LAST_LOG}" ||
    die "$lang ci did not say its toolchain does not match"
}

language_sections javascript testbar test_plants strays docs answers
