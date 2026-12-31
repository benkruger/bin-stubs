#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps

test_sources_shell() {
  say "shell pairs each script with its twin test"
  sources_case shell/bin/lib/sources.sh "bin/tool test/bin/tool_test.sh" "lib/c.sh test/lib/c_test.sh"
}

run_tests test_sources_shell
