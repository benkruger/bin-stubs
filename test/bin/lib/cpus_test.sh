#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
run_tests test_knob_formulas test_knob_set test_knob_saved test_knob_tests test_pool test_forgotten_job
