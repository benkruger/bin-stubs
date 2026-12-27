#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
language_sections shell testbar test_plants strays docs named
run_tests test_dispatch_tool_args test_shell_shared_folder test_shell_free_slot test_shell_longest_first test_knob_files
