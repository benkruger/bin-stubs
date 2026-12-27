#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
language_sections typescript changed_files root_settings
language_sections rails root
run_tests test_vitest_files test_cleanup test_left_out test_app_language test_option_values test_settings_root test_settings_root_ci test_cargo_workspace
