#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"
run_tests test_bare_guards test_guards_scans test_guards_file_scans test_guards_setting_scans test_guards_pins test_guards_tools test_guards_markdownlint test_guard_gaps test_backward_wording test_shellcheck_cache test_guards_copy_list test_generated_files test_rule_citations test_claude_rule_names test_generated_suppressions test_vendored_files test_ignored_output test_shellcheck_sources test_swift_limits test_clean_names test_jsx_comments test_own_hooks test_comment_kinds test_middleware_code test_vite_test_keys test_bodyless_tests test_runner_flags test_mocha_marks
