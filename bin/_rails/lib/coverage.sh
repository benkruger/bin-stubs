#!/usr/bin/env bash

# shellcheck source=../../lib/tmp.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/tmp.sh"

coverage_home() {
  local dir
  dir="$(tmp_dir bin-rails-coverage)"
  mkdir "$dir/lib" "$dir/coverage"
  cat >"$dir/lib/coverage_home.rb" <<'RUBY'
# frozen_string_literal: true

return if defined?(CoverageHome)

module CoverageHome
  PATH = ENV.fetch('BIN_COVERAGE_PATH')
  NAME = Module.instance_method(:name)

  def coverage_path(*)
    PATH
  end

  TRACE = TracePoint.new(:class) do |event|
    next unless NAME.bind(event.self).call == 'SimpleCov'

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
