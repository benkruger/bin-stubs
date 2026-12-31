#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load revisit

test_check_glob_latest() { check_case glob-latest; }

run_tests test_check_glob_latest
