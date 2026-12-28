#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"
load twins

test_check_glob_latest() { check_case glob-latest; }

run_tests test_check_glob_latest
