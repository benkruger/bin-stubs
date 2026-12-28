#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../../lib/suite.sh"
load language language_cases toolchain

test_rails_toolchain() {
  say "the Rails toolchain check names a Ruby its pin does not match"
  local app="$WORK/ruby-app" stubs="$WORK/ruby-tools"
  mkdir -p "$app"
  printf '3.4.0\n' >"$app/.ruby-version"
  saying "$stubs/ruby" 'printf 3.3.0'
  PATH="$stubs:$PATH" says "toolchain: Ruby 3.3.0 is active but .ruby-version pins 3.4.0; install it with: rbenv install 3.4.0" \
    "another Ruby" toolchain_probe rails toolchain_check "$app"
}

test_rails_checked_once() { checked_once rails; }

language_sections rails toolchain
run_tests test_rails_checked_once test_rails_toolchain
