#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load revisit

test_check_typescript_6_0() { check_case typescript-6.0; }

run_tests test_check_typescript_6_0
