#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"
load twins

test_wrapper_lint() { wrapper_case lint; }

run_tests test_wrapper_lint
