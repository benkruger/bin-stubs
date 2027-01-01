#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"
load apps

test_sources_rails() {
  say "Rails pairs each source with its twin test"
  sources_case rails/bin/lib/sources.sh "app/models/b.rb test/models/b_test.rb" "lib/c.rb test/lib/c_test.rb"
}

section_source_rules() {
  local app named outside="is a Minitest file outside test/, which bin/test never runs"
  committed_app
  rails_test "$app/script/smoke_test.rb" Smoke smokes "    flunk 'a test outside test/ ran'"
  mkdir -p "$app/vendor/gem"
  cp "$app/script/smoke_test.rb" "$app/vendor/gem/smoke_test.rb"
  ruby_file "$app/script/cafe_test.rb" 'class CafeTest < Minitest::Test' '  def test_cafe' "    assert_equal 4, 'cafe'.length" '  end' 'end'
  expect_fail leaf "test"
  for named in cafe smoke; do
    said "bin/test: script/${named}_test.rb $outside" "test passed a test file that never runs"
  done
  unsaid "vendor/gem" "test failed a test file under vendor/"
  expect_fail leaf ci --changed --test
  said "_test.rb $outside" "ci --changed passed a test file that never runs"
  put_back
  ruby_file "$app/script/checkout_test.rb" 'class CheckoutTest < Split::AbTest' 'end'
  ruby_file "$app/app/models/ab_test.rb" 'module AbTest' '  def self.on?' '    true' '  end' 'end'
  rails_test "$app/test/models/ab_test_test.rb" AbTest on '    assert_predicate AbTest, :on?'
  ruby_file "$app/config/initializers/ab_test.rb" 'Rails.application.config.x.ab_test = true'
  expect_ok leaf "test"
  expect_ok leaf "test" app/models/ab_test.rb
  expect_ok leaf ci --changed --test
}

run_sections source_rules
run_tests test_sources_rails
