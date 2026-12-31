#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load twins

test_svelte_dependencies() { lang_dependencies svelte; }

run_tests test_svelte_dependencies
