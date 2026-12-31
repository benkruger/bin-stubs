#!/usr/bin/env bash

pool_open() {
  local i
  mkfifo "$2"
  exec 9<>"$2"
  for ((i = 0; i < $1; i++)); do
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
