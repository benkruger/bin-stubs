#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language twins

test_sources_python() {
  say "Python pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_python/lib/sources.sh" "src/a/b.py tests/a/test_b.py" "src/c.py tests/test_c.py"
}

language_sections python source_rules
run_tests test_sources_python
