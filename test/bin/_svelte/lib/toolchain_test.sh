#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load toolchain

test_svelte_checked_once() { checked_once svelte; }

run_tests test_svelte_checked_once
