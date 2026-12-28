#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load twins

test_shell_dependencies() { lang_dependencies shell; }

run_tests test_shell_dependencies
