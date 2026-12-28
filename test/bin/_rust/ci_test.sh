#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load ci_plants root same_checks smoke unsafe

test_rust_root_changed() { root_changed rust; }

language_sections rust smoke same_checks ci_plants unsafe
run_tests test_rust_root_changed
