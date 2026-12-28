#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
load twins

test_check_minimatch_latest() { check_case minimatch-latest; }

run_tests test_check_minimatch_latest
