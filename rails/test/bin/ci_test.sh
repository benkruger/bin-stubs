#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_ci_plants() {
  local app
  committed_app
  pending_cops_off
  included_plant
  expect_fail leaf ci --force
  assert_eq "$(grep -c "Layout/EmptyLinesAfterModuleInclusion" "${LAST_LOG}")" 1 "how often rails ci reports one Layout offense"
  put_back
  echo "gem 'bin-stubs-absent', '0.0.1'" >>"$app/Gemfile"
  expect_fail leaf ci --force
  said "packages: gems are missing or Gemfile.lock does not match the Gemfile; run bin/dependencies" "ci ran without a gem its Gemfile names"
}

section_changed_plants() {
  local app
  committed_app
  system_tests
  expect_ok leaf ci --changed
  put_back
  ruby_file "$app/lib/lonely.rb" 'module Lonely' 'end'
  expect_fail leaf ci --changed
  said "no mirrored test for lib/lonely.rb → test/lib/lonely_test.rb" "ci --changed passed a lib/ source with no twin"
  rm -r "${app:?}/lib"
  printf '\n' >>"$app/test/models/add_test.rb"
  interrupted ci --changed
  cut_short bundle "\"exec rails zeitwerk:check\") kill -KILL \"\$PPID\"; exit 1 ;; \"exec rails test \"*) exit 1" ci --changed
  said "step 'build' failed" "ci did not report its killed build step"
}

section_moved() {
  local app
  committed_app
  ruby_module "$app/lib/shift.rb" Shift '    1'
  rails_test "$app/test/lib/shift_test.rb" Shift 'returns one' '    assert_equal 1, Shift.call'
  ruby_module "$app/app/models/gone.rb" Gone '    1'
  rails_test "$app/test/models/gone_test.rb" Gone 'returns one' '    assert_equal 1, Gone.call'
  save_all "a source to move and a pair to delete"
  mkdir -p "$app/app/lib"
  mv "$app/lib/shift.rb" "$app/app/lib/shift.rb"
  expect_ok leaf ci --changed
  rm "$app/app/models/gone.rb" "$app/test/models/gone_test.rb"
  expect_ok leaf "test"
}

section_unsafe() {
  committed_app
  unsafe_case bundle bundler-audit "Vulnerabilities found!"
}

section_advisories() {
  local app
  committed_app
  perl -pi -e "print \"gem 'rake', '12.3.2'\\n\" if /^gem 'rubocop'/" "$app/Gemfile"
  HELD=rake expect_ok leaf dependencies
  : >"$WORK/advisory-db.marker"
  REAL_AUDIT=1 expect_fail leaf_only lint ci
  said "Name: rake" "ci let a gem with an advisory through"
  said "bin/dependencies: bundler-audit found an unsafe package (above)"
  [ "$BUNDLER_AUDIT_DB/.git/FETCH_HEAD" -nt "$WORK/advisory-db.marker" ] ||
    die "rails bin/ci updated an advisory database other sections share"
  mkdir -p "$app/config"
  printf '%s\n' '---' 'ignore:' '  - CVE-2020-8130' >"$app/config/bundler-audit.yml"
  REAL_AUDIT=1 expect_ok leaf_only lint ci
}

run_sections smoke same_checks ci_plants changed_plants moved unsafe advisories
