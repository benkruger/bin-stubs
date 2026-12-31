#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load sections

section_toolchain() {
  committed_app
  wrong_pin .python-version
}

run_sections toolchain
