#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language toolchain

test_python_toolchain() {
  say "the Python scripts' toolchain setup never lets uv download a Python"
  (
    unset UV_PYTHON_DOWNLOADS
    # shellcheck source=/dev/null
    . "$BIN_STUBS/bin/_python/lib/toolchain.sh"
    [ "${UV_PYTHON_DOWNLOADS:-}" = never ]
  ) || die "the Python scripts let uv download a Python"
}

test_python_checked_once() { checked_once python; }

language_sections python toolchain
run_tests test_python_toolchain test_python_checked_once
