#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load open

test_open_rails() {
  say "rails bin/open"
  local repo stubs home log
  open_repo
  run_log env STUB_SERVES=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" PORT=4001 "$repo/bin/open" rails
  assert_rc 0 "rails bin/open"
  grep -qx "bundle exec rails server -b 127.0.0.1 -p 4001" "$log" || die "rails bin/open ran the wrong command"
  grep -qx "open http://127.0.0.1:4001" "$log" || die "rails bin/open never opened the browser"
  server_ended rails
  PORT=4001 port_taken rails
  port_taken rails --port 4001
}

run_tests test_open_rails
