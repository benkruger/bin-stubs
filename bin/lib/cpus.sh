#!/usr/bin/env bash

KNOB=""
KNOB_VAR=""
KNOB_LEAST=1
POOL=0
KNOBS_HOME="${BASH_SOURCE[0]}"
[[ "$KNOBS_HOME" == /* ]] || KNOBS_HOME="$PWD/$KNOBS_HOME"
KNOBS_HOME="${KNOBS_HOME%/*}"

knob_named() {
  KNOB_LEAST=1
  case "$1" in
    apps) KNOB_VAR=BIN_KNOB_APPS ;;
    files) KNOB_VAR=BIN_KNOB_FILES ;;
    steps) KNOB_VAR=BIN_KNOB_STEPS ;;
    batches) KNOB_VAR=BIN_KNOB_BATCHES ;;
    tests)
      KNOB_VAR=BIN_KNOB_TESTS
      KNOB_LEAST=0
      ;;
    tools)
      KNOB_VAR=BIN_KNOB_TOOLS
      KNOB_LEAST=0
      ;;
    *) return 1 ;;
  esac
}

knobs_saved() {
  local file="$KNOBS_HOME/../../.ci-knobs" id word value i lines=0 words=()
  export BIN_KNOBS_READ=1
  [ -f "$file" ] || return 0
  id="$("$KNOBS_HOME/../_ci-timeout" --machine)"
  [ -n "$id" ] || return 0
  while read -r -a words || [ "${#words[@]}" -gt 0 ]; do
    [ "${words[0]:-}" = "$id" ] || continue
    lines=$((lines + 1))
    if [ "$lines" -gt 1 ]; then
      echo "bin/lib/cpus.sh: .ci-knobs has more than one line for this computer ($id); keep one" >&2
      exit 2
    fi
    for ((i = 1; i < ${#words[@]}; i++)); do
      word="${words[$i]}"
      value="${word#*=}"
      if [[ "$word" != *=* ]] || ! knob_named "${word%%=*}"; then
        echo "bin/lib/cpus.sh: .ci-knobs: '$word' on this computer's line ($id) is not a setting;" \
          "write apps, files, steps, batches, tests or tools, as in files=8" >&2
        exit 2
      fi
      if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$((10#$value))" -lt "$KNOB_LEAST" ]; then
        echo "bin/lib/cpus.sh: .ci-knobs: the ${word%%=*} setting on this computer's line ($id)" \
          "must be a whole number of at least $KNOB_LEAST, got '$value'" >&2
        exit 2
      fi
      [ -n "${!KNOB_VAR:-}" ] || export "$KNOB_VAR=$((10#$value))"
    done
  done <"$file"
}

knob() {
  local name="$1" value
  if ! knob_named "$name"; then
    echo "bin/lib/cpus.sh: no setting named '$name'" >&2
    exit 2
  fi
  value="${!KNOB_VAR:-}"
  if [ -z "$value" ] && [ -z "${BIN_KNOBS_READ:-}" ]; then
    knobs_saved
    knob_named "$name"
    value="${!KNOB_VAR:-}"
  fi
  if [ -n "$value" ]; then
    if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$((10#$value))" -lt "$KNOB_LEAST" ]; then
      echo "bin/lib/cpus.sh: the $name setting must be a whole number of at least $KNOB_LEAST, got '$value'" >&2
      exit 2
    fi
    KNOB="$((10#$value))"
    return 0
  fi
  case "$name" in
    tests | tools) KNOB=0 ;;
    steps) KNOB=4 ;;
    apps)
      KNOB=$(($(getconf _NPROCESSORS_ONLN) / 2))
      [ "$KNOB" -ge 1 ] || KNOB=1
      [ "$KNOB" -le 4 ] || KNOB=4
      ;;
    *) KNOB="$(getconf _NPROCESSORS_ONLN)" ;;
  esac
}

pool_open() {
  local i
  POOL="$1"
  [ "$POOL" -gt 0 ] || return 0
  mkfifo "$2"
  exec 9<>"$2"
  for ((i = 0; i < POOL; i++)); do
    printf . >&9
  done
}

pooled() {
  local rc=0
  read -r -n 1 -u 9 _
  "$@" 9>&- &
  wait "$!" || rc=$?
  printf . >&9
  return "$rc"
}

recorded() {
  local result="$1" rc=0
  shift
  "$@" &
  wait "$!" || rc=$?
  printf '%s\n' "$rc" >"$result"
}

job_passed() {
  local rc=1
  [ -s "$1" ] || wait "$2" 2>/dev/null || true
  [ ! -s "$1" ] || read -r rc <"$1"
  return "$rc"
}
