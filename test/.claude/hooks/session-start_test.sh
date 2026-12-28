#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

test_session_start() {
  say "session-start runs bin/ci once when a cloud session starts"
  run_log env -u CLAUDE_CODE_REMOTE "$BIN_STUBS/.claude/hooks/session-start"
  assert_rc 0 "session-start outside the cloud"
  [ ! -s "${LAST_LOG}" ] || die "session-start ran something outside the cloud"
  local cloud="$WORK/cloud" source
  mkdir -p "$cloud/bin"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "bin/ci ran"' >"$cloud/bin/ci"
  chmod +x "$cloud/bin/ci"
  for source in resume clear compact; do
    run_log env CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$cloud" \
      "$BIN_STUBS/.claude/hooks/session-start" < <(printf '{"source":"%s"}\n' "$source")
    assert_rc 0 "session-start on $source"
    [ ! -s "${LAST_LOG}" ] || die "session-start ran bin/ci again on $source"
  done
  run_log env CLAUDE_CODE_REMOTE=true CLAUDE_PROJECT_DIR="$cloud" \
    "$BIN_STUBS/.claude/hooks/session-start" < <(printf '{"source":"startup"}\n')
  assert_rc 0 "session-start on startup"
  grep -qx "bin/ci ran" "${LAST_LOG}" || die "session-start did not run bin/ci when a cloud session started"
}

run_tests test_session_start
