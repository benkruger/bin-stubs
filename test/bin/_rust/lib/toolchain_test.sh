#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
language_sections rust toolchain ci_plants
run_tests test_rust_channel test_rust_toolchain_no_install test_rust_checked_once test_rust_toolchain_missing
