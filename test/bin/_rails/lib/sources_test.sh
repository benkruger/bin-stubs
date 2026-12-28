#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language twins

test_sources_rails() {
  say "Rails pairs each source with its twin test"
  sources_case "$BIN_STUBS/bin/_rails/lib/sources.sh" "app/models/b.rb test/models/b_test.rb" "lib/c.rb test/lib/c_test.rb"
}

language_sections rails source_rules
run_tests test_sources_rails
