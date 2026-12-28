#!/usr/bin/env bash

# shellcheck source=../../lib/tmp.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/tmp.sh"

only_short_coverage() {
  [ "$1" -eq 2 ] && awk '$2 == "runs," { line = $0 } END { exit !(line ~ / 0 failures, 0 errors,/) }' "$2"
}

coverage_home() {
  local dir
  dir="$(tmp_dir bin-rails-coverage)"
  mkdir "$dir/lib" "$dir/coverage"
  cat >"$dir/lib/coverage_home.rb" <<'RUBY'
# frozen_string_literal: true

module CoverageHome
  PATH = ENV.fetch('BIN_COVERAGE_PATH')

  def coverage_path(*)
    PATH
  end

  def start(...)
    merge_subprocesses(true) if respond_to?(:merge_subprocesses)
    super
  end

  TRACE = TracePoint.new(:class) do |event|
    next unless event.self.name == 'SimpleCov'

    event.self.singleton_class.prepend(CoverageHome)
    TRACE.disable
  end
  TRACE.enable
end
RUBY
  export BIN_COVERAGE_PATH="$dir/coverage"
  export RUBYLIB="$dir/lib${RUBYLIB:+:$RUBYLIB}"
  export RUBYOPT="${RUBYOPT:+$RUBYOPT }-rcoverage_home"
}
