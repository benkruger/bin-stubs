#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load dependencies language newest seeds

section_advisories() {
  local repo app
  fresh_app
  brakeman_plant "$app"
  expect_fail leaf "$app" "$lang" dependencies
  grep -q "Command Injection" "${LAST_LOG}" || die "rails bin/dependencies let a Brakeman warning through"
  rm -r "$app/app/controllers"
  hold_back "$repo" rake
  echo "gem 'rake', '12.3.2'" >>"$app/Gemfile"
  : >"$WORK/advisory-db.marker"
  REAL_AUDIT=1 expect_fail leaf "$app" "$lang" dependencies
  grep -q "Name: rake" "${LAST_LOG}" || die "rails bin/dependencies let a gem with an advisory through"
  [ "${BUNDLER_AUDIT_DB:-}/.git/FETCH_HEAD" -nt "$WORK/advisory-db.marker" ] ||
    die "rails bin/dependencies updated an advisory database other sections share"
  mkdir -p "$app/config"
  printf '%s\n' '---' 'ignore:' '  - CVE-2020-8130' >"$app/config/bundler-audit.yml"
  REAL_AUDIT=1 expect_ok leaf "$app" "$lang" dependencies
}

test_rails_dependencies_once() {
  say "Rails' bin/dependencies never re-checks what its update just installed"
  local stubs="$WORK/deps-once" app="$WORK/deps-once-app" calls="$WORK/deps-once-calls"
  mkdir -p "$stubs" "$app"
  calls_stub "$stubs" bundle "$calls"
  : >"$calls"
  expect_ok forgetting env PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_rails/dependencies"
  assert_eq "$(sort "$calls" | tr '\n' ';')" \
    "bundle exec brakeman --quiet --no-pager --exit-on-warn --exit-on-error;bundle exec bundler-audit check --update;bundle update --all;" \
    "the tools Rails bin/dependencies ran"
}

language_sections rails advisories
run_tests test_rails_dependencies_once
