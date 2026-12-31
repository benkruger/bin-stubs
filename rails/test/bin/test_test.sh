#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_spaced() {
  local repo app
  ensure_template
  mkdir -p "$WORK/with space"
  repo="$WORK/with space/${TEMPLATE##*/}"
  clone_dir "$TEMPLATE" "$repo"
  keep "$repo"
  app="$repo/$lang"
  expect_ok leaf "test"
  said "$HELD_ONE" "test failed in a folder with a space"
}

section_changed_scope() {
  local repo app half_body half_test idle more
  committed_app
  half_body=$'# frozen_string_literal: true\n\nmodule Half\n  module_function\n\n  def call(number)\n    return 0 unless number.positive?\n\n    number / 2\n  end\nend'
  half_test="$(rails_test /dev/stdout Half halves '    assert_equal 2, Half.call(4)')"
  idle="$(rails_test /dev/stdout Add idles '    assert true')"
  more="$(perl -0pe "s/\n  end\nend\n\z/\n  end\n\n  test 'adds again' do\n    assert_equal 4, Add.call(2, 2)\n    assert_equal 0, Half.call(0)\n  end\nend\n/" "$app/$TWIN")"
  changed_scope "$idle" "$more" app/models/half.rb "$half_body" test/models/half_test.rb "$half_test"
  rails_test "$app/$TWIN" Add 'adds wrong' '    assert_equal 2, Half.call(4)' '    assert_equal 5, Add.call(2, 2)'
  expect_fail leaf "test" "$TWIN"
  said " 1 failures, 0 errors," "bin/test did not run the failing test"
}

section_coverage_gap() {
  local repo app body
  committed_app
  body=$'# frozen_string_literal: true\n\nmodule Add\n  module_function\n\n  def call(left, right)\n'
  body+=$'    return right if left.negative?\n\n    left + right\n  end\nend'
  coverage_gap "$body" 'Branch coverage \(50\.00%\) is below the expected minimum coverage \(100\.00%\)'
}

section_simplecov() {
  local repo app helper stubs="$WORK/jq-stubs"
  committed_app
  helper="$app/test/test_helper.rb"
  ruby_file "$helper" "require_relative '../config/environment'" "require 'rails/test_help'"
  expect_fail leaf "test"
  said "bin/test: SimpleCov wrote no results; test/test_helper.rb starts it" "a run SimpleCov wrote no results for passed"
  put_back
  saying "$stubs/jq" 'case "$*" in' '  *"--arg real"*) exit 5 ;;' 'esac' "exec \"$(command -v jq)\" \"\$@\""
  PATH="$stubs:$PATH" expect_fail leaf "test"
  said "bin/test: could not read SimpleCov's results" "a coverage report jq could not read passed"
  printf '%s\n' '' 'module ActiveSupport' '  class TestCase' '    parallelize(workers: 2, threshold: 0)' '  end' 'end' >>"$helper"
  expect_ok leaf "test"
  said "$HELD_ONE" "test lost the coverage of Rails' parallel test workers"
  put_back
  perl -0pi -e "s/(  enable_coverage :branch\n)/\$1  coverage_dir 'elsewhere'\n/" "$helper"
  expect_ok leaf "test"
  said "$HELD_ONE" "test lost the coverage of an app that names its own coverage folder"
  [ ! -e "$app/coverage" ] && [ ! -e "$app/elsewhere" ] || die "rails test wrote SimpleCov's results inside the app"
  put_back
  perl -0pi -e "s/(  enable_coverage :branch\n)/\$1  skip '\/app\/'\n/" "$helper"
  expect_fail leaf "test"
  said "app/models/add.rb has no coverage row" "a SimpleCov filter hid a source"
}

section_warnings() {
  local repo app
  committed_app
  ruby_module "$app/app/models/warned.rb" Warned '    unused = 1' '    2'
  rails_test "$app/test/models/warned_test.rb" Warned 'returns two' '    assert_equal 2, Warned.call'
  RUBYOPT=-W0 expect_fail leaf "test"
  said "Ruby warning (no-warnings gate)" "test let a Ruby warning through"
  ruby_module "$app/app/models/warned.rb" Warned "    warn 'left is negative'"
  rails_test "$app/test/models/warned_test.rb" Warned 'says so' "    assert_output(nil, \"left is negative\\n\") { Warned.call }"
  expect_ok leaf "test" app/models/warned.rb
}

section_setup() {
  local repo app
  committed_app
  cp "$app/Gemfile.lock" "$WORK/lock.keep"
  printf 'gem "json"\n' >>"$app/Gemfile"
  expect_fail leaf "test"
  said "run bin/dependencies" "test ran on a Gemfile its lockfile does not match"
  cmp -s "$app/Gemfile.lock" "$WORK/lock.keep" || die "rails rewrote Gemfile.lock outside bin/dependencies"
  put_back
  printf '%s\n' 'test:' '  adapter: sqlite3' '  database: db/test.sqlite3' >"$app/config/database.yml"
  expect_fail leaf "test"
  said "rails (db:test:prepare)" "an app with a database was tested without preparing it"
}

section_folders() {
  local repo app path
  committed_app
  system_tests
  rails_test "$app/test/integration/flow_test.rb" Flow flow '    assert_equal 1, 1'
  rails_test "$app/test/support/helpers_test.rb" Helpers helps '    assert_equal 1, 1'
  expect_ok leaf "test"
  said "$HELD_ONE" "an integration, system, support or fixture test that has no source failed"
  put_back
  ruby_module "$app/lib/greeter.rb" Greeter "    'hi'"
  ruby_file "$app/test/lib/greeter_test.rb" "require 'test_helper'" "require_relative '../../lib/greeter'" '' \
    'class GreeterTest < ActiveSupport::TestCase' "  test 'greets' do" "    assert_equal 'hi', Greeter.call" '  end' 'end'
  ruby_module "$app/app/lib/wallet.rb" Wallet '    1'
  rails_test "$app/test/lib/wallet_test.rb" Wallet counts '    assert_equal 1, Wallet.call'
  for path in lib/greeter.rb test/lib/greeter_test.rb test/lib/wallet_test.rb; do
    expect_ok leaf "test" "$path"
    said "$HELD_ONE" "test on $path did not hold its source"
  done
  expect_ok leaf "test"
  put_back
  ruby_module "$app/app/models/orphan.rb" Orphan '    1'
  ruby_module "$app/lib/app/models/orphan.rb" LibOrphan '    1'
  rails_test "$app/test/models/orphan_test.rb" Orphan passes '    assert true'
  ruby_file "$app/test/lib/app/models/orphan_test.rb" "require 'test_helper'" \
    "require_relative '../../../../lib/app/models/orphan'" '' 'class LibOrphanTest < ActiveSupport::TestCase' \
    "  test 'calls' do" '    assert_equal 1, LibOrphan.call' '  end' 'end'
  expect_fail leaf "test"
  said "bin/test: app/models/orphan.rb has no coverage row (need 100%)" "a source was matched to another file's coverage row"
}

section_strays() {
  local repo app
  committed_app
  stray_paths
  empty_twin "require 'test_helper'"
  orphan_test test/models/ghost_test.rb "$(rails_test /dev/stdout Ghost ghost '    assert_equal 1, 1')"
  printf '\n' | tee -a "$app/$SOURCE" >>"$app/$TWIN"
  expect_ok leaf "test"
  said "$HELD_ONE" "test did not hold the changed source to the bar"
}

run_sections spaced changed_scope coverage_gap simplecov warnings setup folders strays
