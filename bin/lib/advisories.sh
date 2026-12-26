#!/usr/bin/env bash

# shellcheck source=cpus.sh
. "$(dirname "${BASH_SOURCE[0]}")/cpus.sh"

audit_start() {
  AUDIT_LOG="$(tmp_file bin-audit)"
  recorded "$AUDIT_LOG.rc" audit_packages >"$AUDIT_LOG" 2>&1 &
  AUDIT_PID=$!
}

audit_held() {
  local tool="$1" branch="$2" finds="$3"
  if job_passed "$AUDIT_LOG.rc" "$AUDIT_PID"; then
    return 0
  fi
  cat "$AUDIT_LOG" >&2
  if grep -qiE '[0-9]+ (known |[a-z]+ severity )?vulnerabilit|^vulnerabilities found' "$AUDIT_LOG"; then
    echo "bin/ci: gate RED ($branch) — $tool found $finds (above)." >&2
  elif grep -qE 'network timeout at:|Response timeout while|Idle timeout reached|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|error sending request for url|Could not resolve host' "$AUDIT_LOG"; then
    echo "bin/ci: gate RED ($branch) — the network did not answer $tool (above)." >&2
  else
    echo "bin/ci: gate RED ($branch) — $tool could not run (above)." >&2
  fi
  return 1
}
