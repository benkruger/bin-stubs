#!/usr/bin/env bash

STEP_NAMES=()
STEP_PIDS=()
STEP_LOGS=()

steps_stop() {
  local pid
  for pid in "${STEP_PIDS[@]+"${STEP_PIDS[@]}"}"; do
    [ -z "$pid" ] || kill -TERM "$pid" 2>/dev/null || true
  done
  for pid in "${STEP_PIDS[@]+"${STEP_PIDS[@]}"}"; do
    [ -z "$pid" ] || wait "$pid" 2>/dev/null || true
  done
  rm -f "$STEPS_LOG" "$STEPS_LOG".*
  exit 130
}

steps_init() {
  STEP_NAMES=()
  STEP_PIDS=()
  STEP_LOGS=()
  STEPS_DIR="$1"
  STEPS_FORCE="$2"
  STEPS_HASH="$3"
  STEPS_LOG="$4"
  STEPS_BRANCH="$5"
  STEPS_WARNINGS="$6"
  STEPS_NO_RECORD=0
  [ "${7:-}" != "--no-record" ] || STEPS_NO_RECORD=1
  trap steps_stop INT TERM HUP
}

start_step() {
  local name="$1" step_log
  shift
  STEP_NAMES+=("$name")
  if [ "$STEPS_NO_RECORD" -eq 0 ] && [ "$STEPS_FORCE" -eq 0 ] && [ -f "$STEPS_DIR/ci-$name-sentinel" ] &&
    [ "$(cat "$STEPS_DIR/ci-$name-sentinel")" = "$STEPS_HASH" ]; then
    STEP_PIDS+=("")
    STEP_LOGS+=("")
    return 0
  fi
  step_log="$STEPS_LOG.$name"
  "$@" >"$step_log" 2>&1 &
  STEP_PIDS+=("$!")
  STEP_LOGS+=("$step_log")
}

steps_spin() {
  local spin_label="$1" i=0 frames="|/-\\"
  while :; do
    printf '\rbin/ci: %s %s ' "$spin_label" "${frames:i++%4:1}"
    sleep 0.1
  done
}

finish_steps() {
  local i name label rc mark sp failed=()
  for i in "${!STEP_NAMES[@]}"; do
    name="${STEP_NAMES[$i]}"
    label="[$((i + 1))/${#STEP_NAMES[@]}] $name"
    if [ -z "${STEP_PIDS[$i]}" ]; then
      echo "bin/ci: $label ✓ (unchanged since it passed)"
      continue
    fi
    sp=""
    if [ -t 1 ]; then
      steps_spin "$label" &
      sp=$!
    fi
    rc=0
    wait "${STEP_PIDS[$i]}" || rc=$?
    if [ -n "$sp" ]; then
      kill "$sp" 2>/dev/null || true
      wait "$sp" 2>/dev/null || true
      printf '\r\033[K'
    fi
    cat "${STEP_LOGS[$i]}" >>"$STEPS_LOG"
    if [ "$rc" -eq 0 ] && [ -n "$STEPS_WARNINGS" ] && grep -qiE "$STEPS_WARNINGS" "${STEP_LOGS[$i]}"; then
      echo "bin/ci: step '$name' printed a warning (above); a warning fails the gate" >>"$STEPS_LOG"
      rc=1
    fi
    rm -f "${STEP_LOGS[$i]}"
    mark="✓"
    if [ "$rc" -eq 0 ]; then
      if [ "$STEPS_NO_RECORD" -eq 0 ]; then
        mkdir -p "$STEPS_DIR"
        printf '%s\n' "$STEPS_HASH" >"$STEPS_DIR/ci-$name-sentinel"
      fi
    else
      mark="✗"
      failed+=("$name")
    fi
    echo "bin/ci: $label $mark"
  done
  [ "${#failed[@]}" -gt 0 ] || return 0
  cat "$STEPS_LOG" >&2
  for name in "${failed[@]}"; do
    echo "bin/ci: gate RED ($STEPS_BRANCH) — step '$name' failed (above)." >&2
  done
  return 1
}
