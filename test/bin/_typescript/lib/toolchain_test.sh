#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
language_sections typescript toolchain audit
run_tests test_typescript_checked_once test_node_toolchain_missing test_npm_links test_npm_workspace
