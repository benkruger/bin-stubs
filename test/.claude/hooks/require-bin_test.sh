#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
run_tests test_hooks test_hook_parts test_hook_tools test_hook_runners test_hook_pull test_hook_landing test_hook_launchers test_hook_installs test_hook_git_reads test_hook_git_writes test_hook_forms
