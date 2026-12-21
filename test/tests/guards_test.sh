#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
run_tests test_bare_guards test_guards_scans test_guards_pins test_guards_tools test_guards_markdownlint test_guard_gaps test_backward_wording test_shellcheck_cache test_guards_copy_list test_generated_files
