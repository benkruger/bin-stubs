#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load toolchain

test_javascript_checked_once() { checked_once javascript; }

run_tests test_javascript_checked_once
