#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load build_plants rust

test_rust_offline_build() { rust_offline build; }

language_sections rust build_plants
run_tests test_rust_offline_build
