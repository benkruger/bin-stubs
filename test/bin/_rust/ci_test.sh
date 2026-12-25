#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
language_sections rust sentinels ci_plants changed changed_files changed_ci
run_tests test_rust_root_changed test_built_rust
