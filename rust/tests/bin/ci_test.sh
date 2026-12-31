#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_unsafe() {
  committed_app
  unsafe_case cargo "cargo audit" "error: 1 vulnerability found!"
}

section_not_timed() {
  local unbuilt="bin/ci: not timed: its packages had to be built first"
  committed_app
  expect_ok leaf ci --force
  said "$unbuilt" "ci did not say it built its packages"
  expect_ok leaf ci --force
  unsaid "$unbuilt" "ci said it built packages the last run built"
}

run_sections smoke same_checks unsafe not_timed
