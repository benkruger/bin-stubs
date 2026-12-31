#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load gate

covered() {
  coverage_home
  ruby "$1"
}

coverage_probe() {
  export -f covered
  helper_probe "$WORK" rails/bin/lib/coverage.sh covered "$1"
}

test_coverage_rails() {
  say "Rails' coverage helper sends SimpleCov's results to the run folder"
  printf '%s\n' 'module SimpleCov' '  module Configuration' '    def coverage_path' "      'coverage'" '    end' '  end' \
    '  extend Configuration' 'end' 'print SimpleCov.coverage_path' >"$WORK/simplecov.rb"
  run_log coverage_probe "$WORK/simplecov.rb"
  assert_rc 0 "a Ruby run under the coverage helper"
  [[ "$(cat "${LAST_LOG}")" == "$TMPDIR"/bin.??????/??????/coverage ]] ||
    die "SimpleCov's results would land in $(cat "${LAST_LOG}"), not the script's temp folder"
  printf '%s\n' 'module SimpleCov' '  module Configuration' '    def start = print("started")' '  end' '  extend Configuration' 'end' \
    'SimpleCov.start' >"$WORK/simplecov.rb"
  expect_ok coverage_probe "$WORK/simplecov.rb"
  assert_eq "$(cat "${LAST_LOG}")" "started" "a SimpleCov with no merge_subprocesses"
}

run_tests test_coverage_rails
