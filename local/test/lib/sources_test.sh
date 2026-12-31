#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_sources() {
  say "local pairs each script with its twin test"
  sources_case local/lib/sources.sh "commands/tool test/commands/tool_test.sh" "lib/c.sh test/lib/c_test.sh"
}

run_tests test_sources
