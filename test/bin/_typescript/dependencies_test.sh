#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language newest plants seeds

section_audit() {
  local repo app
  committed_app
  audit_on_skip "$app" "$lang"
  export REAL_AUDIT=1
  (cd "$app" && npm pkg set dependencies.lodash=4.17.20)
  hold_back "$repo" lodash
  rm "$app/package-lock.json"
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang ci ran with a package missing"
  expect_ok leaf "$app" "$lang" dependencies
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "npm audit found a moderate or worse advisory" "${LAST_LOG}" ||
    die "$lang let a package with an advisory through"
  grep -qE "^lodash +" "${LAST_LOG}" || die "$lang audit failed without naming lodash's advisory"
}

language_sections typescript audit
