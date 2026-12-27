#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
run_tests test_dispatch test_shared_passes test_dispatch_select test_dispatch_paths test_dispatch_path_args test_dispatch_tool_args test_changed_empty test_git_failures test_jobs test_interrupt test_root_app test_root_paths test_dispatch_changed_ci test_suite_beside_apps test_knob_apps test_dispatch_unprimed test_main_kept_clean test_dispatch_named_app test_duration test_built_rust test_root_check test_ci_time test_root_format
