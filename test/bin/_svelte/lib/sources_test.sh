#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
language_sections svelte lint_plants source_rules
run_tests test_sources_svelte test_svelte_dependencies test_file_kinds
