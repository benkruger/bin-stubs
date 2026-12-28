#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load inputs lint_plants rust

test_rust_offline_lint() { rust_offline lint; }

language_sections rust lint_plants named refusals
run_tests test_rust_offline_lint
