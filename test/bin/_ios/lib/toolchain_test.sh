#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
language_sections ios toolchain
run_tests test_ios_checked_once test_ios_version test_ios_toolchain_missing test_ios_bundles
