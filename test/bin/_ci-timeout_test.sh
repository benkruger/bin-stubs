#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
run_tests test_ci_time test_ci_time_beside_suite test_ci_time_slower_beside_suite test_ci_time_company test_ci_time_uneven test_ci_timeout_failed_write
