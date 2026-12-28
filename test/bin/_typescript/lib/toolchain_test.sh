#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load toolchain

test_typescript_checked_once() { checked_once typescript; }

run_tests test_typescript_checked_once
