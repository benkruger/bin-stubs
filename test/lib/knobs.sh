#!/usr/bin/env bash

KNOBS=(BIN_KNOB_APPS BIN_KNOB_FILES BIN_KNOB_STEPS BIN_KNOB_BATCHES BIN_KNOB_TESTS BIN_KNOB_TOOLS)

untuned() {
  local name drop=()
  for name in "${KNOBS[@]}"; do
    drop+=(-u "$name")
  done
  env "${drop[@]}" BIN_KNOBS_READ=1 "$@"
}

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
