#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
language_sections ios xcode xcode_packages xcode_schemes
run_tests test_xcode_targets test_ios_toolchain_missing
