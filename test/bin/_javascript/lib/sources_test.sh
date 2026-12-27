#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
language_sections javascript source_rules
run_tests test_sources_javascript test_file_kinds test_root_js test_npm_workspace
