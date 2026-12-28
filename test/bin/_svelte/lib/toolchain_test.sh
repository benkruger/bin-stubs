#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../../lib/suite.sh"
load toolchain

test_svelte_checked_once() { checked_once svelte; }

run_tests test_svelte_checked_once
