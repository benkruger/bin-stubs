#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
language_sections javascript ci_plants
run_tests test_steps test_steps_no_record test_edited_run test_steps_stop test_knob_steps
