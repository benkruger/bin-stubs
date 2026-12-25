#!/usr/bin/env bash

# shellcheck source=../../lib/apps.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/apps.sh"

# shellcheck source=../../lib/deletions.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/deletions.sh"

lang_changed_files() {
  changed_files vendor tmp log coverage
}

NESTED_APPS=()
if [ "$(pwd -P)" = "$(git rev-parse --show-toplevel 2>/dev/null)" ]; then
  for nested_dir in */; do
    nested_dir="${nested_dir%/}"
    if [ -d "$nested_dir" ] && is_app_dir "$PWD/$nested_dir"; then
      NESTED_APPS+=("$nested_dir")
    fi
  done
fi

in_nested_app() {
  local dir
  for dir in ${NESTED_APPS[@]+"${NESTED_APPS[@]}"}; do
    case "$1" in
      "$dir"/*) return 0 ;;
    esac
  done
  return 1
}

no_rubocop() {
  [[ "$1" =~ ^db/[^/]*schema\.rb$ ]] || in_nested_app "$1"
}

names_targets() {
  [ "${#NESTED_APPS[@]}" -gt 0 ] || compgen -G "db/*schema.rb" >/dev/null
}

rubocop_targets() {
  local path listing
  RUBOCOP_TARGETS=()
  listing="$(bundle exec rubocop --list-target-files)" || return 1
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    no_rubocop "$path" || RUBOCOP_TARGETS+=("$path")
  done <<<"$listing"
}

is_source() {
  case "$1" in
    app/*.rb | lib/*.rb) return 0 ;;
    *) return 1 ;;
  esac
}

is_test() {
  case "$1" in
    test/system/* | test/dummy/* | test/fixtures/*) return 1 ;;
    test/*_test.rb) return 0 ;;
    *) return 1 ;;
  esac
}

MINITEST_BASES="Minitest::Test Minitest::Spec Minitest::Unit::TestCase MiniTest::Test MiniTest::Spec
MiniTest::Unit::TestCase ActiveSupport::TestCase ActionDispatch::IntegrationTest ActionDispatch::SystemTestCase
ActionController::TestCase ActionView::TestCase ActionMailer::TestCase ActionMailbox::TestCase ActiveJob::TestCase
ActionCable::TestCase ActionCable::Channel::TestCase ActionCable::Connection::TestCase Rails::Generators::TestCase
ApplicationSystemTestCase"

minitest_file() {
  MINITEST_BASES="$MINITEST_BASES" RUBYOPT='' RUBYLIB='' ruby --disable-gems -rripper -e '
    BASES = ENV.fetch("MINITEST_BASES").split
    HELPER = %r{(\A|/)(test_helper|minitest_helper)(\.rb)?\z|\Aminitest(/|\z)}

    def const_path(node)
      return unless node.is_a?(Array)
      case node[0]
      when :var_ref, :const_ref, :top_const_ref
        node[1][1] if node[1].is_a?(Array) && node[1][0] == :@const
      when :const_path_ref
        parent = const_path(node[1])
        [parent, node[2][1]].join("::") if parent && node[2].is_a?(Array)
      end
    end

    def collect(node, out = [], &pick)
      return out unless node.is_a?(Array)
      found = pick.call(node)
      out << found if found
      node.each { |child| collect(child, out, &pick) }
      out
    end

    def ident(node)
      node[1] if node.is_a?(Array) && node[0] == :@ident
    end

    def call_parts(node)
      case node[0]
      when :command then [nil, ident(node[1]), node[2]]
      when :command_call then [node[1], ident(node[3]), node[4]]
      when :method_add_arg
        call = node[1]
        return [nil, ident(call[1]), node[2]] if call[0] == :fcall
        [call[1], ident(call[3]), node[2]] if call[0] == :call
      end
    end

    def minitest?(node)
      return false unless node.is_a?(Array)
      if node[0] == :class
        return true if BASES.include?(const_path(node[2]))
      elsif %i[command command_call method_add_arg].include?(node[0])
        receiver, name, args = call_parts(node)
        strings = collect(args) { |n| n[1] if n[0] == :@tstring_content }
        consts = collect(args) { |n| const_path(n) }
        return true if %w[require require_relative load].include?(name) && strings.any? { |s| s.match?(HELPER) }
        return true if name == "new" && const_path(receiver) == "Class" && consts.any? { |c| BASES.include?(c) }
      end
      node.any? { |child| minitest?(child) }
    end

    exit(minitest?(Ripper.sexp(File.read(ARGV[0], encoding: "UTF-8"))) ? 0 : 1)
  ' "$1"
}

is_stray_test() {
  case "$1" in
    test/* | vendor/* | tmp/* | log/* | coverage/*) return 1 ;;
    *_test.rb) ! is_source "$1" && ! in_nested_app "$1" && [ -f "$1" ] && minitest_file "$1" ;;
    *) return 1 ;;
  esac
}

test_for_source() {
  case "$1" in
    app/*)
      local rel="${1#app/}"
      echo "test/${rel%.rb}_test.rb"
      ;;
    lib/*)
      echo "test/${1%.rb}_test.rb"
      ;;
  esac
}

source_for_test() {
  local rel="${1#test/}"
  rel="${rel%_test.rb}.rb"
  case "$rel" in
    lib/*)
      if [ ! -f "$rel" ] && [ -f "app/$rel" ]; then
        rel="app/$rel"
      fi
      printf '%s\n' "$rel"
      ;;
    *) printf 'app/%s\n' "$rel" ;;
  esac
}
