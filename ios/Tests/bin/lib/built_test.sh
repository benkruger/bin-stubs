#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps

section_built() {
  local app unbuilt="bin/ci: not timed: its packages had to be built first"
  committed_app
  expect_ok leaf_only lint ci --force
  said "$unbuilt" "ci did not say it had to build its packages"
  mkdir "$app/.build"
  expect_ok leaf_only lint ci --force
  said "$unbuilt" "ci did not say it had to build its packages in an empty build folder"
  expect_ok leaf_only lint ci --force
  unsaid "$unbuilt" "ci said it had to build packages the last run built"
}

run_sections built
