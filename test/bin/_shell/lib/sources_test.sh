#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load twins

test_sources_shell() {
  say "shell pairs each script with its twin test"
  sources_case "$BIN_STUBS/bin/_shell/lib/sources.sh" "bin/tool test/bin/tool_test.sh" "lib/c.sh test/lib/c_test.sh"
}

run_tests test_sources_shell
