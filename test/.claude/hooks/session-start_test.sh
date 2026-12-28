#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"

test_session_start() {
  say "session-start runs bin/ci once when a cloud session starts"
  run_log env -u CLAUDE_CODE_REMOTE "$BIN_STUBS/.claude/hooks/session-start"
  assert_rc 0 "session-start outside the cloud"
  [ ! -s "${LAST_LOG}" ] || die "session-start ran something outside the cloud"
  local cloud="$WORK/cloud"
  saying "$cloud/bin/ci" 'echo "bin/ci ran"'
  run_log env CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$cloud" "$BIN_STUBS/.claude/hooks/session-start"
  assert_rc 0 "session-start in the cloud"
  grep -qx "bin/ci ran" "${LAST_LOG}" || die "session-start did not run bin/ci when a cloud session started"
}

run_tests test_session_start
