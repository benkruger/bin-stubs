#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
run_tests test_root_check test_suite_seal test_suite_missing test_root_tests_changed test_check_scripts test_dispatch_path_args
