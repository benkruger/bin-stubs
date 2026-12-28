#!/usr/bin/env bash

POOL=0
KNOBS_HOME="${BASH_SOURCE[0]%/*}"

knob_named() {
  case "$1" in
    apps) KNOB_VAR=BIN_KNOB_APPS ;;
    files) KNOB_VAR=BIN_KNOB_FILES ;;
    steps) KNOB_VAR=BIN_KNOB_STEPS ;;
    batches) KNOB_VAR=BIN_KNOB_BATCHES ;;
    tests) KNOB_VAR=BIN_KNOB_TESTS ;;
    tools) KNOB_VAR=BIN_KNOB_TOOLS ;;
  esac
}

knobs_saved() {
  local file="$KNOBS_HOME/../../.ci-knobs" id i words=() KNOB_VAR
  export BIN_KNOBS_READ=1
  [ -f "$file" ] || return 0
  id="$("$KNOBS_HOME/../_ci-timeout" --machine)"
  [ -n "$id" ] || return 0
  while read -r -a words; do
    [ "${words[0]:-}" = "$id" ] || continue
    for ((i = 1; i < ${#words[@]}; i++)); do
      knob_named "${words[$i]%%=*}"
      [ -n "${!KNOB_VAR:-}" ] || export "$KNOB_VAR=${words[$i]#*=}"
    done
  done <"$file"
}

knob() {
  knob_named "$1"
  if [ -z "${!KNOB_VAR:-}" ] && [ -z "${BIN_KNOBS_READ:-}" ]; then
    knobs_saved
  fi
  KNOB="${!KNOB_VAR:-}"
  [ -z "$KNOB" ] || return 0
  case "$1" in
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

start_job() {
  local log="$1"
  shift
  set -- recorded "$log.rc" "$@"
  [ "$POOL" -eq 0 ] || set -- pooled "$@"
  "$@" >"$log" 2>&1 &
}

job_passed() {
  local rc=1
  [ -s "$1" ] || wait "$2" 2>/dev/null || true
  [ ! -s "$1" ] || read -r rc <"$1"
  return "$rc"
}
