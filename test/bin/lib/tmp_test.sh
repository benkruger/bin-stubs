#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
run_tests test_tmp_home test_tmp_run test_tmp_handed_down test_tmp_sweep test_tmp_refuses test_tmp_stop test_tmp_wipe_drop
