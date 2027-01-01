#!/usr/bin/env bash

untuned() { env -u BIN_KNOB_APPS -u BIN_KNOB_FILES "$@"; }

on_cpus() {
  local stub="$1"
  shift
  untuned PATH="$stub:$PATH" "$@"
}

most_at_once() {
  sort -n "$RUNNING.counts" | tail -n 1 | tr -d ' '
}

counting_tool() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
touch "$RUNNING/$$"
sleep 0.5
find "$RUNNING" -type f | wc -l >>"$RUNNING.counts"
rm "$RUNNING/$$"
EOF
  chmod +x "$1"
}
