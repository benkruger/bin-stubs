#!/usr/bin/env bash

export OWN_SCRIPT=rails
export REPO_IGNORE=$'vendor/\n.bundle/'
export SOURCE=app/models/add.rb TWIN=test/models/add_test.rb
export LINT=app/models/unused.rb LINT_FIND=Naming/VariableName
export LINT_BODY=$'# frozen_string_literal: true\n\nmodule Unused\n  def self.call(inValue)\n    inValue\n  end\nend'
export EXTRA=app/models/extra.rb EXTRA_TWIN=test/models/extra_test.rb
export EXTRA_BODY=$'# frozen_string_literal: true\n\nmodule Extra\n  def self.call\n    1\n  end\nend'

before_section() {
  local shared="$HOME/.local/share/ruby-advisory-db"
  export BUNDLER_AUDIT_DB="$WORK/ruby-advisory-db"
  [ ! -d "$shared" ] || clone_dir "$shared" "$BUNDLER_AUDIT_DB"
}

ruby_file() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' '# frozen_string_literal: true' '' "${@:2}" >"$1"
}

ruby_module() { ruby_file "$1" "module $2" '  def self.call' "${@:3}" '  end' 'end'; }

rails_test() {
  ruby_file "$1" "require 'test_helper'" '' "class ${2}Test < ActiveSupport::TestCase" "  test '$3' do" "${@:4}" '  end' 'end'
}

system_tests() {
  rails_test "$app/test/system/home_test.rb" Home 'runs only under bin/qa' "    flunk 'bin/test ran a system test'"
  mkdir -p "$app/test/fixtures/files" "$app/test/dummy"
  cp "$app/test/system/home_test.rb" "$app/test/fixtures/files/sample_test.rb"
  cp "$app/test/system/home_test.rb" "$app/test/dummy/smoke_test.rb"
}

interrupted() { cut_short bundle '"exec rails zeitwerk:check" | "exec rails test "*) kill -INT 0; sleep 1; exit 130' "$@"; }

pending_cops_off() {
  cp "$app/.rubocop.yml" "$WORK/rubocop.keep"
  grep -v NewCops "$WORK/rubocop.keep" >"$app/.rubocop.yml"
}

included_plant() {
  ruby_file "$app/app/models/included.rb" 'class Included' '  include Comparable' '  def self.all' '    1' '  end' 'end'
}

stub_app() {
  local tool
  repo="$(new_repo)"
  keep "$repo"
  stubs="$repo/.stubs"
  log="$repo/stub.log"
  app="$repo/rails"
  add_app "$app" rails
  printf "source 'https://rubygems.org'\n" >"$app/Gemfile"
  ruby -e 'print RUBY_VERSION' >"$app/.ruby-version"
  for tool in "$@"; do
    saying "$stubs/$tool" "printf '$tool %s\\n' \"\$*\" >>\"\$STUB_LOG\""
  done
}

stubbed() {
  : >"$log"
  run_log env PATH="$stubs:$PATH" STUB_LOG="$log" "$@"
}

clean_audit bundle "exec bundler-audit"
