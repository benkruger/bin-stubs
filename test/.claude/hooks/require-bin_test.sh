#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
run_tests test_hooks test_hook_parts test_hook_assignments test_hook_subscripts test_hook_find test_hook_tools test_hook_runners test_hook_questions test_hook_pull test_hook_landing test_hook_folder test_hook_node test_hook_env test_hook_launchers test_hook_ruby test_hook_pager test_hook_installs test_hook_git_reads test_hook_git_writes
