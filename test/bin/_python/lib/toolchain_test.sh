#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load language toolchain

test_python_checked_once() { checked_once python; }

language_sections python toolchain
run_tests test_python_checked_once
