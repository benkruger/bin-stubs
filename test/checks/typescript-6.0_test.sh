#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load twins

test_check_typescript_6_0() { check_case typescript-6.0; }

run_tests test_check_typescript_6_0
