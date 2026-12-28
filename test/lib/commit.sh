#!/usr/bin/env bash

fake_claude() {
  FAKE_CLAUDE="$WORK/fake-claude"
  CLAUDE_LOG="$WORK/claude.log"
  mkdir -p "$FAKE_CLAUDE"
  cat >"$FAKE_CLAUDE/claude" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
cat >"$FAKE_CLAUDE_LOG.prompt"
echo "audit $*" >>"$FAKE_CLAUDE_LOG"
if [ "${FAKE_AUDIT:-}" = none ]; then
  echo '{"type":"result","is_error":false}'
else
  printf '{"type":"result","is_error":false,"structured_output":{"findings":%s}}\n' "${FAKE_AUDIT:-[]}"
fi
EOF
  chmod +x "$FAKE_CLAUDE/claude"
}

stand_in_ci() {
  cat >"$1/bin/ci" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
for check in checks/*; do
  [ ! -x "$check" ] || "$check"
done
EOF
}

commit() {
  local vars=()
  while [ "$1" != "--" ]; do
    vars+=("$1")
    shift
  done
  shift
  : >"$CLAUDE_LOG"
  rm -f "$CLAUDE_LOG.prompt"
  run_log env PATH="$FAKE_CLAUDE:$PATH" FAKE_CLAUDE_LOG="$CLAUDE_LOG" \
    "${vars[@]}" "${repo:?}/bin/commit" "$@" <<<"${COMMIT_MESSAGE-$(message "Add notes.")}"
}

sessions() { cut -d' ' -f1 "$CLAUDE_LOG" | tr '\n' ' '; }
