#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"

coverage_probe() {
  bash -c '. "$1"; coverage_home; ruby "$2"' _ "$BIN_STUBS/bin/_rails/lib/coverage.sh" "$1"
}

test_coverage_rails() {
  say "Rails' coverage helper sends SimpleCov's results to the run folder"
  printf '%s\n' 'module SimpleCov' '  module Configuration' '    def coverage_path' "      'coverage'" '    end' '  end' \
    '  extend Configuration' 'end' 'print SimpleCov.coverage_path' >"$WORK/simplecov.rb"
  run_log coverage_probe "$WORK/simplecov.rb"
  assert_rc 0 "a Ruby run under the coverage helper"
  [[ "$(cat "${LAST_LOG}")" == "$BIN_TMP_RUN"/*/bin-rails-coverage.*/coverage ]] ||
    die "SimpleCov's results would land in $(cat "${LAST_LOG}"), not the run folder"
  printf '%s\n' 'module SimpleCov' '  module Configuration' '    def start = print("started")' '  end' '  extend Configuration' 'end' \
    'SimpleCov.start' >"$WORK/simplecov.rb"
  expect_ok coverage_probe "$WORK/simplecov.rb"
  assert_eq "$(cat "${LAST_LOG}")" "started" "a SimpleCov with no merge_subprocesses"
}

run_tests test_coverage_rails
