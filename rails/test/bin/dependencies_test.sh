#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_rails_dependencies() {
  say "Rails' bin/dependencies only updates the app's gems"
  local app log
  stub_app bundle
  : >"$app/Gemfile"
  stubbed CI=1 "$app/bin/dependencies"
  assert_rc 0 "rails bin/dependencies"
  assert_eq "$(cat "$log")" "bundle update --all" "the tools Rails bin/dependencies ran"
}

test_gem_newest() {
  say "gems move past their ranges to their newest version, but for one a check holds back"
  local app="$WORK/shop"
  git init -q "$app"
  cat >"$app/Gemfile" <<'EOF'
# frozen_string_literal: true

source 'https://rubygems.org'

gem 'base64', require: false
gem 'mustermann', '~> 1.0'
gem 'rack', '2.2.0'
gem 'rake', '12.3.3'
gem 'tilt', '>= 1.0'
gem "thor", "< 1.2", require: false
gem 'tzinfo', '~> 2.0'
EOF
  give_bin rails "$app"
  expect_ok env CI=1 HELD=rake BUNDLE_PATH="$WORK/gems" "$app/bin/dependencies"
  ranges_match "$app/Gemfile" "^gem 'base64', require: false" "^gem 'mustermann', '~> ([2-9]|[1-9][0-9])\." \
    "^gem 'rack', '~> ([3-9]|[1-9][0-9])\." "^gem 'rake', '12\.3\.3'" "^gem 'tilt', '>= 1\.0'" \
    '^gem "thor", "~> [0-9.]+", require: false' "^gem 'tzinfo', '~> "
  ranges_match "$app/Gemfile.lock" '^    rake \(12\.3\.3\)'
  cp "$app/Gemfile.lock" "$WORK/lock.keep"
  export CI=1 BUNDLE_PATH="$WORK/gems-again"
  expect_ok "$app/bin/dependencies" --locked
  expect_ok "$app/bin/dependencies" --check
  printf "gem 'mini_mime'\n" >>"$app/Gemfile"
  expect_fail "$app/bin/dependencies" --locked
  cmp -s "$app/Gemfile.lock" "$WORK/lock.keep" || die "bin/dependencies --locked changed the lockfile"
}

test_gem_put_back() {
  say "Rails' bin/dependencies puts back the Gemfile and Gemfile.lock when the newest versions do not install"
  local app="$WORK/shop" stubs="$WORK/stubs" had
  git init -q "$app"
  give_bin rails "$app"
  saying "$stubs/bundle" 'cat Gemfile' 'echo new >Gemfile.lock' 'exit 1'
  for had in "" old; do
    printf "gem 'rack', '2.2.0'\n" >"$app/Gemfile"
    [ -z "$had" ] || printf 'old\n' >"$app/Gemfile.lock"
    expect_fail env CI=1 PATH="$stubs:$PATH" "$app/bin/dependencies"
    grep -qx "gem 'rack'" "${LAST_LOG}" || die "the install did not see the newest ranges"
    grep -q "the newest versions do not install together (above), so Gemfile is as it was" "${LAST_LOG}" ||
      die "a failed move to the newest versions did not say so"
    assert_eq "$(cat "$app/Gemfile")" "gem 'rack', '2.2.0'" "the Gemfile after a failed move"
    assert_eq "$(cat "$app/Gemfile.lock" 2>/dev/null)" "$had" "Gemfile.lock after a failed move"
  done
}

test_gem_audit() {
  say "bundler-audit says when the network did not answer and when it could not run"
  local app="$WORK/shop" stubs="$WORK/stubs"
  git init -q "$app"
  give_bin rails "$app"
  saying "$stubs/bundle" 'echo "fatal: Could not resolve host: github.com"' 'exit 1'
  PATH="$stubs:$PATH" says "bin/dependencies: the network did not answer bundler-audit (above)" "an audit with no network" \
    "$app/bin/dependencies" --audit
  saying "$stubs/bundle" 'exit 1'
  PATH="$stubs:$PATH" says "bin/dependencies: bundler-audit could not run (above)" "an audit that breaks" "$app/bin/dependencies" --audit
}

run_tests test_rails_dependencies test_gem_newest test_gem_put_back test_gem_audit
