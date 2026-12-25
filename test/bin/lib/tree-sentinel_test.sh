#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
run_tests test_fingerprint test_root_reads test_config_chains test_rubocop_chain test_shell_reads test_rust_includes test_xcode_groups test_env_files test_hash_places
