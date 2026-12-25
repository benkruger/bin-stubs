#!/usr/bin/env bash

# shellcheck source=tmp.sh
. "${BASH_SOURCE[0]%/*}/tmp.sh"
# shellcheck source=cpus.sh
. "${BASH_SOURCE[0]%/*}/cpus.sh"
# shellcheck source=warnings.sh
. "${BASH_SOURCE[0]%/*}/warnings.sh"

STEP_NAMES=()
STEP_PIDS=()
STEP_LOGS=()

steps_init() {
  STEP_NAMES=()
  STEP_PIDS=()
  STEP_LOGS=()
  STEPS_FORCE="$1"
  STEPS_HASH="$2"
  STEPS_LOG="$3"
  STEPS_BRANCH="$4"
  STEPS_WARNINGS="$5"
  [ -z "$STEPS_WARNINGS" ] || unset NO_COLOR NODE_DISABLE_COLORS
  STEPS_NO_RECORD=0
  [ "${6:-}" != "--no-record" ] || STEPS_NO_RECORD=1
  trap 'tmp_stop 5; exit 130' INT TERM HUP
  knob steps
  POOL=0
  if [ "$KNOB" -lt 4 ]; then
    pool_open "$KNOB" "$(tmp_dir bin-steps)/slots"
  fi
}

start_step() {
  local name="$1" step_log
  shift
  STEP_NAMES+=("$name")
  if [ "$STEPS_NO_RECORD" -eq 0 ] && [ "$STEPS_FORCE" -eq 0 ] && passes_held "$STEPS_HASH" "$name"; then
    STEP_PIDS+=("")
    STEP_LOGS+=("")
    return 0
  fi
  step_log="$STEPS_LOG.$name"
  rm -f "$step_log.rc"
  if [ "$POOL" -gt 0 ]; then
    pooled recorded "$step_log.rc" "$@" >"$step_log" 2>&1 &
  else
    recorded "$step_log.rc" "$@" >"$step_log" 2>&1 &
  fi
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

STEPS_END="sentinel written"
save_steps() {
  local name
  if [ "$(tree_hash again)" = "$STEPS_HASH" ]; then
    for name in "$@"; do
      pass_save "$name" "$STEPS_HASH"
    done
    return 0
  fi
  STEPS_END="no sentinel: the hash of what the steps read changed during the run"
  for name in "$@"; do
    pass_unsaved "$name"
  done
}

say_green() {
  echo "bin/ci: gate green ($STEPS_BRANCH)${1:+ — $1} — $STEPS_END."
}

finish_steps() {
  local i name label rc mark sp failed=() passed=()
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
    job_passed "${STEP_LOGS[$i]}.rc" "${STEP_PIDS[$i]}" || rc=$?
    if [ -n "$sp" ]; then
      kill "$sp" 2>/dev/null || true
      wait "$sp" 2>/dev/null || true
      printf '\r\033[K'
    fi
    cat "${STEP_LOGS[$i]}" >>"$STEPS_LOG"
    if [ "$rc" -eq 0 ] && [ -n "$STEPS_WARNINGS" ] && printed_warning "$STEPS_WARNINGS" "${STEP_LOGS[$i]}"; then
      echo "bin/ci: step '$name' printed a warning (above); a warning fails the gate" >>"$STEPS_LOG"
      rc=1
    fi
    mark="✓"
    if [ "$rc" -eq 0 ]; then
      passed+=("$name")
    else
      mark="✗"
      failed+=("$name")
    fi
    echo "bin/ci: $label $mark"
  done
  [ "$STEPS_NO_RECORD" -ne 0 ] || [ "${#passed[@]}" -eq 0 ] || save_steps "${passed[@]}"
  [ "${#failed[@]}" -gt 0 ] || return 0
  cat "$STEPS_LOG" >&2
  for name in "${failed[@]}"; do
    echo "bin/ci: gate RED ($STEPS_BRANCH) — step '$name' failed (above)." >&2
  done
  return 1
}
