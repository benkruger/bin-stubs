#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections knobs

test_rails_lint_tools() {
  say "rails bin/lint takes tools at once from its knob"
  local app stubs
  stub_app
  mkdir -p "$stubs"
  counting_tool "$stubs/bundle"
  export RUNNING="$WORK/tools-running"
  mkdir "$RUNNING"
  expect_ok env PATH="$stubs:$PATH" BIN_KNOB_TOOLS=1 FLOW_CHECKED_APP="$app" "$app/bin/lint"
  assert_eq "$(most_at_once)" 1 "the most tools rails bin/lint ran at once with the knob at 1"
  assert_eq "$(wc -l <"$RUNNING.counts" | tr -d ' ')" 2 "the tools rails bin/lint ran with the knob at 1"
  rm "$RUNNING.counts"
  expect_ok untuned PATH="$stubs:$PATH" FLOW_CHECKED_APP="$app" "$app/bin/lint"
  assert_eq "$(most_at_once)" 2 "the most tools rails bin/lint ran at once with no knob set"
  unset RUNNING
}

brakeman_plant() {
  ruby_file "$app/app/controllers/run_controller.rb" 'class RunController < ActionController::Base' '  def index' \
    '    system("echo #{params[:name]}")' '  end' 'end'
}

section_rubocop() {
  local app
  committed_app
  pending_cops_off
  ruby_file "$app/app/models/chars.rb" 'class Chars' '  def self.all' "    'abc'.split('')" '  end' 'end'
  expect_fail leaf lint app/models/chars.rb
  said "Style/StringChars" "lint let a pending RuboCop cop stay off"
  mkdir -p "$app/lib/tasks" "$app/app/views"
  printf '%s\n' 'task :hello do' '  puts "hi"' 'end' >"$app/lib/tasks/hello.rake"
  printf 'unused = 1\n' >>"$app/bin/rails"
  printf 'json.unused do\n  other = 1\nend\n' >"$app/app/views/show.json.jbuilder"
  expect_fail leaf lint lib/tasks/hello.rake bin/rails app/views/show.json.jbuilder README.md
  said "lib/tasks/hello.rake" "lint skipped a Ruby file that is not .rb"
  said "bin/rails" "lint skipped a Ruby script known by its shebang"
  said "show.json.jbuilder" "lint skipped a Ruby file RuboCop includes by name"
  put_back
  printf 'loose = 1\n' >"$app/app/models/loose.rb"
  RUBOCOP_OPTS="--only Lint/Syntax" expect_fail leaf lint app/models/loose.rb
  said "app/models/loose.rb" "lint let RUBOCOP_OPTS narrow RuboCop"
}

section_brakeman() {
  local app
  committed_app
  brakeman_plant
  expect_fail leaf lint app/controllers/run_controller.rb
  said "✓ rails (rubocop)" "the Brakeman plant tripped RuboCop"
  said "Command Injection" "lint let a Brakeman warning through"
  ruby_module "$app/app/models/unused.rb" Unused '    unused = 1' '    2'
  printf '# Notes\n\n#Heading\n' >"$app/NOTES.md"
  mkdir "$app/db"
  printf '%s\n' '# This file is auto-generated' 'ActiveRecord::Schema[8.1].define(version: 2026_01_01_000000) do' \
    '  create_table "items", force: :cascade do |t|' '    t.string "name"' '  end' 'end' >"$app/db/schema.rb"
  cp "$app/db/schema.rb" "$WORK/schema.keep"
  expect_ok leaf format db/schema.rb
  cmp -s "$app/db/schema.rb" "$WORK/schema.keep" || die "rails format rewrote the schema Rails writes"
  expect_fail leaf ci --force
  unsaid "db/schema.rb" "lint or format failed the schema Rails writes"
  said "step 'lint' failed" "lint passed a RuboCop finding"
  said "Lint/UselessAssignment" "lint did not show the RuboCop finding"
  said "Command Injection" "lint stopped at its first failing tool"
  unsaid "NOTES.md" "lint linted Markdown the guards lint"
}

run_sections rubocop brakeman changed_lint twinless deleted refusals fresh
run_tests test_rails_lint_tools
