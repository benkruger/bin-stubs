#!/usr/bin/env bash

HOOK_AT_ONCE=8

hook_answer() {
  local rc=0
  jq -n --arg c "$2" "{tool_input:{command:\$c}}" |
    "$BIN_STUBS/.claude/hooks/require-bin" >"$1.out" 2>&1 || rc=$?
  printf '%s\n' "$rc" >"$1.rc"
}

hook_answers() {
  local want="$1" says="$2" dir cmd rc i=0
  shift 2
  dir="$(mktemp -d "$WORK/answers.XXXXXX")"
  for cmd in "$@"; do
    hook_answer "$dir/$i" "$cmd" &
    i=$((i + 1))
    [ $((i % HOOK_AT_ONCE)) -ne 0 ] || wait
  done
  wait
  i=0
  for cmd in "$@"; do
    LAST_LOG="$dir/$i.out"
    rc="$(cat "$dir/$i.rc")"
    [ "$rc" -eq "$want" ] || die "exit $rc, expected $want — require-bin on: $cmd"
    [ -z "$says" ] || grep -qF "$says" "$LAST_LOG" || die "require-bin did not say \"$says\" for: $cmd"
    i=$((i + 1))
  done
}

hook_blocks() { hook_answers 2 "Blocked: $1" "${@:2}"; }
