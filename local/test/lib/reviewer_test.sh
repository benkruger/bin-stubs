#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load commands

test_reviewer() {
  say "a reviewer gets its prompt and its schema, can only read, and gives back its answer"
  local flags
  fake_claude
  echo "Judge this." >prompt
  assert_eq "$(with_lib reviewer reviewer prompt '{"type":"object"}' "$WORK")" '{"findings":[]}' "the reviewer's answer"
  assert_eq "$(cat "$CLAUDE_LOG.prompt")" "Judge this." "the prompt"
  flags='-p --output-format json --json-schema {"type":"object"} --setting-sources  --no-session-persistence'
  flags+=' --permission-mode dontAsk --tools Read,Glob,Grep --allowedTools Read Glob Grep'
  assert_eq "$(cat "$CLAUDE_LOG")" "audit $flags" "the reviewer's flags"
  run_log env FAKE_AUDIT=none bash -c ". \"$LOCAL/lib/reviewer.sh\"; reviewer prompt '{}' \"$WORK\""
  [ "$LAST_RC" -ne 0 ] || die "a reviewer with no answer passed"
}

run_tests test_reviewer
