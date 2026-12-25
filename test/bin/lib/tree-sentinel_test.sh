#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
run_tests test_fingerprint test_root_reads test_config_chains test_xcode_groups test_hash_places test_hash_forms test_toml_forms
