#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
tests=(test_npm_newest test_python_newest test_rust_newest test_gem_newest test_held_packages test_built_rust test_npm_workspace)
! on_mac || tests+=(test_swift_newest)
run_tests "${tests[@]}"
